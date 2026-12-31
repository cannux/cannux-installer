#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Checks the Calamares configuration in calamares/.

    check-config.py CALAMARES_SOURCE

CALAMARES_SOURCE is a checkout of Calamares at the version Debian ships, so each module's
settings are checked against the schemas that version uses. Also checks that every module in
the sequence has its settings, that no settings file is left unused, that the branding is
complete, and that every script the installer runs is in scripts/.
"""
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

import jsonschema
import yaml

REPO = Path(__file__).resolve().parent.parent
CONFIG = REPO / "calamares"
MODULES = CONFIG / "modules"
# Modules that take no settings file.
NO_CONFIG = {"summary", "localecfg", "hwclock", "initramfscfg"}
SCRIPT_PATH = "/usr/lib/cannux-installer/"

errors = []


def error(message):
    errors.append(message)
    print(f"error: {message}")


def load(path):
    with open(path, encoding="utf-8") as f:
        return yaml.safe_load(f)


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    calamares = Path(sys.argv[1])
    if not (calamares / "src" / "modules").is_dir():
        sys.exit(f"{calamares} isn't a Calamares checkout")

    settings = load(CONFIG / "settings.conf")
    instances = {f"{i['module']}@{i.get('id', i['module'])}": i for i in settings.get("instances", [])}

    used = set()
    checked = set()
    for phase in settings["sequence"]:
        for step in next(iter(phase.values())):
            module, _, instance = step.partition("@")
            if instance:
                if step not in instances:
                    error(f"settings.conf: {step} is in the sequence but not in instances")
                    continue
                config = instances[step].get("config", f"{module}.conf")
            else:
                config = f"{module}.conf"
            if not (calamares / "src" / "modules" / module).is_dir():
                error(f"settings.conf: {module} isn't a Calamares module")
                continue
            if module in NO_CONFIG:
                print(f"ok: {step} (takes no settings)")
                continue
            path = MODULES / config
            if not path.is_file():
                error(f"{step}: modules/{config} is missing")
                continue
            used.add(config)
            if config in checked:
                continue
            checked.add(config)
            check_module(calamares, module, path)
            if module == "shellprocess":
                check_scripts(path)

    for path in sorted(MODULES.glob("*.conf")):
        if path.name not in used:
            error(f"modules/{path.name} isn't used by any step in settings.conf")

    check_branding(settings)
    check_kept_packages(settings)
    check_filesystem_tools()

    if errors:
        sys.exit(f"{len(errors)} problem(s) found.")
    print("All Calamares settings are valid.")


# Packages the installed system needs, which the live image has only as dependencies of
# calamares-settings-cannux: the packages step removes that package, and apt would remove these
# with it, so shellprocess@cannux-keep must mark them as wanted first.
NEEDED_AFTER_REMOVAL = {
    "cryptsetup", "cryptsetup-initramfs",              # unlocking an encrypted disk at boot
    "dosfstools", "e2fsprogs", "btrfs-progs", "xfsprogs",  # checking the disks at boot
    "efibootmgr", "grub2-common", "grub-efi-amd64-bin", "grub-pc-bin",  # the boot loader steps
}


def check_kept_packages(settings):
    exec_steps = [step for phase in settings["sequence"] if "exec" in phase for step in phase["exec"]]
    keep, removal = "shellprocess@cannux-keep", "packages"
    if keep not in exec_steps or removal not in exec_steps:
        error(f"settings.conf: {keep} and {removal} must both be in the exec sequence")
        return
    if exec_steps.index(keep) > exec_steps.index(removal):
        error(f"settings.conf: {keep} must run before {removal}, which removes the live session's tools")
    script = " ".join(load(MODULES / "shellprocess-cannux-keep.conf").get("script", []))
    kept = set(script.split()) - {"apt-mark", "manual"}
    for pkg in sorted(NEEDED_AFTER_REMOVAL - kept):
        error(f"shellprocess-cannux-keep.conf: {pkg} isn't kept, so removing the live tools would remove it")
    control = (REPO / "debian" / "control").read_text(encoding="utf-8")
    depends = re.search(r"^Depends:(.*?)(?=^\S)", control, re.M | re.S).group(1)
    depends = {d.strip().split()[0] for d in depends.replace("\n", " ").split(",") if d.strip()}
    for pkg in sorted(kept - depends):
        error(f"shellprocess-cannux-keep.conf: {pkg} isn't a dependency of calamares-settings-cannux, so it may not be installed")


# The package with the tools that create (and check) each file system the installer can make.
FILESYSTEM_TOOLS = {"ext4": "e2fsprogs", "btrfs": "btrfs-progs", "xfs": "xfsprogs",
                    "fat32": "dosfstools", "vfat": "dosfstools"}


def check_filesystem_tools():
    """Every file system the installer can create needs its tools in the live image: Calamares
    formats with them, and fails at that step without them (as an EFI install did without
    dosfstools)."""
    partition = load(MODULES / "partition.conf")
    wanted = set(partition.get("availableFileSystemTypes", [])) | {partition.get("defaultFileSystemType")}
    wanted |= {"fat32"}  # the EFI system partition
    wanted |= {entry.get("filesystem") for entry in partition.get("partitionLayout", [])} - {"unknown", None}
    control = (REPO / "debian" / "control").read_text(encoding="utf-8")
    depends = re.search(r"^Depends:(.*?)(?=^\S)", control, re.M | re.S).group(1)
    depends = {d.strip().split()[0] for d in depends.replace("\n", " ").split(",") if d.strip()}
    for fs in sorted(f for f in wanted if f):
        tool = FILESYSTEM_TOOLS.get(fs)
        if tool is None:
            error(f"partition.conf: no known tools package for the {fs} file system; add it to FILESYSTEM_TOOLS")
        elif tool not in depends:
            error(f"partition.conf offers {fs}, but its tools ({tool}) aren't a dependency, so formatting would fail")


def check_module(calamares, module, path):
    data = load(path)
    if not isinstance(data, dict):
        error(f"modules/{path.name}: not a set of settings")
        return
    schema_path = calamares / "src" / "modules" / module / f"{module}.schema.yaml"
    if not schema_path.is_file():
        print(f"ok: modules/{path.name} (Calamares has no schema for {module})")
        return
    schema = load(schema_path)
    validator = jsonschema.Draft7Validator(schema)
    problems = sorted(validator.iter_errors(data), key=lambda e: list(e.path))
    for problem in problems:
        where = "/".join(str(p) for p in problem.path) or "(top)"
        error(f"modules/{path.name}: {where}: {problem.message}")
    if not problems:
        print(f"ok: modules/{path.name} (valid for Calamares' {module} schema)")


def check_scripts(path):
    for command in load(path).get("script", []):
        if isinstance(command, dict):
            command = command["command"]
        for script in re.findall(re.escape(SCRIPT_PATH) + r"([\w.-]+)", command):
            if not (REPO / "scripts" / script).is_file():
                error(f"modules/{path.name}: scripts/{script} doesn't exist")


def check_branding(settings):
    name = settings["branding"]
    folder = CONFIG / "branding" / name
    desc_path = folder / "branding.desc"
    if not desc_path.is_file():
        error(f"branding/{name}/branding.desc is missing")
        return
    desc = load(desc_path)
    if desc.get("componentName") != name:
        error(f"branding.desc: componentName must be {name}")
    for key, file in desc.get("images", {}).items():
        if not (folder / file).is_file():
            error(f"branding.desc: {key} {file} is missing")
    slideshow = desc.get("slideshow")
    if isinstance(slideshow, str) and not (folder / slideshow).is_file():
        error(f"branding.desc: slideshow {slideshow} is missing")
    if desc.get("uploadServer", {}).get("type") != "none":
        error("branding.desc: uploadServer type must be none, so logs never leave the computer")
    for key in ("productName", "versionedName", "bootloaderEntryName"):
        if not desc.get("strings", {}).get(key):
            error(f"branding.desc: strings/{key} is missing")
    if isinstance(slideshow, str) and (folder / slideshow).is_file():
        check_translations(folder, name, slideshow)
    print(f"ok: branding/{name}")


def check_translations(folder, name, slideshow):
    """Every qsTr() string in the slideshow must have a finished translation in each language
    file, and the language files must not keep strings the slideshow no longer has."""
    qml = (folder / slideshow).read_text(encoding="utf-8")
    strings = {s.replace('\\"', '"') for s in re.findall(r'qsTr\(\s*"((?:[^"\\]|\\.)*)"\s*\)', qml)}
    if not strings:
        error(f"branding/{name}/{slideshow}: no text marked with qsTr(), so nothing can be translated")
        return
    context = Path(slideshow).stem
    files = sorted((folder / "lang").glob(f"calamares-{name}_*.ts"))
    if not files:
        error(f"branding/{name}/lang/ has no translations (calamares-{name}_<language>.ts)")
    for ts in files:
        root = ET.parse(ts).getroot()
        found = {}
        for ctx in root.iter("context"):
            if ctx.findtext("name") != context:
                continue
            for message in ctx.iter("message"):
                translation = message.find("translation")
                found[message.findtext("source")] = translation
        for s in sorted(strings):
            translation = found.get(s)
            if translation is None:
                error(f"{ts.name}: no translation for \"{s}\"")
            elif not (translation.text or "").strip() or translation.get("type") in ("unfinished", "obsolete", "vanished"):
                error(f"{ts.name}: the translation of \"{s}\" is not finished")
        for s in sorted(set(found) - strings):
            error(f"{ts.name}: \"{s}\" is no longer in {slideshow}; remove it")
        print(f"ok: {ts.name} ({len(strings)} strings)")


if __name__ == "__main__":
    main()
