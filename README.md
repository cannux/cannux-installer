<p align="center">
  <a href="https://cannux.ca/">
    <img src="https://cannux.ca/images/Tuque.svg" alt="Tuque, the Cannux mascot" width="96">
  </a>
</p>

<h1 align="center">cannux-installer</h1>

<p align="center">
  The Cannux installer: Calamares settings, branding and helper scripts.<br>
  <a href="https://cannux.ca/">cannux.ca</a> ·
  <a href="https://github.com/cannux/cannux">Main repository</a> ·
  <a href="https://cannux.ca/fr/">Français</a>
</p>

> **Status: being tested.** The settings are checked against the schemas of the Calamares version Debian ships, and the helper scripts are tested, on every change. The installer is in the desktop test image, as "Install Cannux", and is being tested on virtual machines; it isn't ready to install Cannux on a computer you rely on. The pictures are placeholders made from Tuque until the installer artwork is drawn.

## What it is

[Calamares](https://calamares.io/) is the installer many Linux distributions use. This repository builds `calamares-settings-cannux`, the package that turns it into the Cannux installer: which steps it shows, Cannux's defaults, its branding, and a few scripts for what Calamares doesn't do on its own for a Debian live image.

## What the installer does

| Step | Cannux default |
| --- | --- |
| **Language** | English or French. The time zone defaults to Toronto, and people pick theirs on the map. |
| **Keyboard** | Every layout, including Canadian French and Canadian Multilingual. |
| **Disk** | Nothing is chosen until the person picks: erase the disk, install alongside, or partition by hand. Fresh installs get a 1 GB `/boot` partition and the rest for the system, ext4 with a swap file. |
| **Encryption** | Ticked by default; people untick it to opt out. LUKS2, which protects the passphrase with Argon2, and the passphrase is asked once, on Tuque's boot screen. `/boot` holds only the kernel and initramfs and isn't encrypted, because GRUB can't unlock LUKS2 (decision 0011). With manual partitioning, an encrypted system needs its own `/boot` partition; the installer checks before copying anything. |
| **Account** | The person's account can use `sudo`. The root account stays locked, as on Debian when no root password is given. Passwords need at least 8 characters. "Log in automatically" skips the login screen. |
| **Boot loader** | GRUB, for EFI computers (with Secure Boot, through Debian's signed shim and GRUB) and BIOS computers. |

**Nothing is sent outside the computer.** There is no internet check, no online location lookup, and the installation log is never uploaded (Calamares can send it to a public paste service; Cannux turns that off). The installer works without a network.

The installed system has none of the live session's tools: the installer removes live-boot, live-config, Calamares and itself, and the live image's boot test.

### Secure Boot and the "debian" EFI folder

On EFI computers, GRUB is installed in the EFI folder `debian`, not `cannux`. Debian's signed GRUB, which Secure Boot needs, has that folder name built in and looks for its settings there. The boot menu itself says Cannux. A Cannux-signed GRUB would remove this, once Cannux signs its own boot loader.

## How it works

Calamares runs these steps in order once the person clicks Install. The `shellprocess@cannux-*` steps are Cannux's scripts, in `scripts/`:

| Step | What it does |
| --- | --- |
| `partition`, `mount` | Prepares and mounts the disk. |
| `shellprocess@cannux-boot-layout` | `check-boot-layout`: stops, before anything is copied, if the system is encrypted but `/boot` isn't a separate unencrypted partition, which only manual partitioning can lead to. |
| `unpackfs` | Copies the live system (`live/filesystem.squashfs` on the live medium). |
| `machineid`, `fstab`, `locale`, `keyboard`, `localecfg`, `luksbootkeyfile`, `users`, `displaymanager`, `hwclock` | Sets up the new system. `displaymanager` writes GDM's automatic login, if chosen. `luksbootkeyfile` adds nothing when `/boot` is separate. |
| `shellprocess@cannux-account-picture` | `account-picture`: gives the new account Tuque's picture instead of Debian's. |
| `shellprocess@cannux-kernel` | `copy-kernel`: makes sure the kernel is in the new system's `/boot`, from the live medium if needed. |
| `shellprocess@cannux-keep` | Marks the disk encryption tools and GRUB programs as wanted, so removing the installer in the next step doesn't remove them with it. |
| `packages` | Removes the live session's tools. Nothing is downloaded. |
| `shellprocess@cannux-cleanup` | Removes the live image's boot test, which would otherwise report a failure on every start. |
| `shellprocess@cannux-encryption` | `encryption-keyfile`: if a key file was added (an encrypted system with `/boot` inside it), lets the initramfs use it. With the default layout there is none, and it does nothing. |
| `initramfscfg`, `initramfs` | Builds the initramfs. |
| `shellprocess@cannux-bootloader-packages` | `bootloader-packages`: installs the GRUB packages that match the computer (EFI or BIOS), from the live medium's package archive if it has one, otherwise from the network. |
| `grubcfg`, `bootloader` | Installs GRUB. |
| `shellprocess@cannux-efi-fallback` | `efi-fallback`: on EFI computers, puts Debian's signed shim at the fallback path (`EFI/BOOT/BOOTX64.EFI`), which a computer starts when it has no boot entry for the system, so it works with Secure Boot on. Calamares puts GRUB there, which Secure Boot refuses. |
| `umount` | Finishes. |

## What cannux-live must provide

When the installer is added to the live image, the live image needs:

- `calamares-settings-cannux`, which pulls in Calamares, `cryptsetup`, `cryptsetup-initramfs`, `efibootmgr` and the GRUB programs (`grub2-common`, `grub-efi-amd64-bin`, `grub-pc-bin`), plus the recommended `grub-efi-amd64-signed` and `shim-signed`.
- A desktop session to run Calamares in. The package brings its own launcher, `install-cannux`, which runs Calamares as root in the GNOME session the way Debian's live images do (`xhost` for root, then `pkexec calamares`), and sets the live system's `/etc/fstab` aside while it runs. "Install Cannux" goes in the menu and first on the taskbar, and the screen doesn't lock during an installation. live-config lets the live user start it without a password.
- So the installer works offline: `grub-efi-amd64`, `grub-efi-amd64-signed`, `shim-signed` and `grub-pc` in the live medium's package archive, through a `config/package-lists/*.list.binary` file. Without them, `bootloader-packages` uses the network, and without a network, GRUB is still installed but isn't re-installed when updated.
- Its boot test still named `cannux-boot-check.service`, which the installer removes.

## Testing

```sh
sh tests/test-scripts.sh                                # helper scripts, against fake systems
git clone --depth 1 --branch v3.3.14 https://github.com/calamares/calamares.git /tmp/calamares
python3 tests/check-config.py /tmp/calamares            # settings, against Calamares' schemas
```

The **Build package** workflow runs both on every change, using the Calamares version Debian ships, then builds the package and checks it with lintian. A second job, **start**, starts Calamares with these settings without a screen, to see that every module and the branding load. It is informational for now.

## Layout

| Path | What it holds | Installed to |
| --- | --- | --- |
| `calamares/settings.conf` | The installer's steps and their order | `/etc/calamares/` |
| `calamares/modules/` | Each step's settings | `/etc/calamares/modules/` |
| `calamares/branding/cannux/` | Names, colours, pictures and the slideshow | `/etc/calamares/branding/cannux/` |
| `scripts/` | Cannux's helper scripts | `/usr/lib/cannux-installer/` |
| `launcher/` | The live session's launcher, menu entry, GNOME settings (taskbar, no screen lock), and the autostart entry that opens the installer when "Install Cannux" was chosen in the boot menu | `/usr/lib/cannux-installer/`, `/usr/share/applications/`, `/usr/share/glib-2.0/schemas/`, `/etc/xdg/autostart/` |
| `tests/` | The checks run by CI | not installed |

Names, version and links in the branding come from `/etc/os-release`, set by Cannux's `base-files`, so they follow each release without editing.

### The slideshow and its translation

The slideshow shown during the installation (`calamares/branding/cannux/show.qml`) is written in English, with each piece of text marked with `qsTr()`. The French is in `calamares/branding/cannux/lang/calamares-cannux_fr.ts`, compiled to a `.qm` file when the package is built. Calamares shows the slideshow in the language chosen on the first page.

When you change or add text in `show.qml`, add or update the same text in the `.ts` file, with its translation. `tests/check-config.py` fails if a string has no finished translation, or if the `.ts` file keeps one the slideshow no longer has. Another language can be added the same way, as `calamares-cannux_<language>.ts`.

## Building

```sh
sudo apt install debhelper qt6-l10n-tools
dpkg-buildpackage -us -uc -b
```

## Contributing

Contributions are welcome. Please read the [contributing guide](https://github.com/cannux/.github/blob/main/CONTRIBUTING.md) and the [security policy](https://github.com/cannux/.github/blob/main/SECURITY.md) and follow the [code of conduct](https://github.com/cannux/.github/blob/main/CODE_OF_CONDUCT.md). All commits must be signed.

## Licence

[GNU General Public License v3.0](LICENCE). The Tuque pictures in `calamares/branding/cannux/` are from [cannux-artwork](https://github.com/cannux/cannux-artwork), under CC BY-SA 4.0.

---

<details>
<summary><strong>Français</strong></summary>

<br>

**cannux-installer** : L'installateur de Cannux : réglages, image de marque et scripts pour Calamares.

> **État : en test.** Les réglages sont vérifiés selon les schémas de la version de Calamares fournie par Debian, et les scripts sont testés, à chaque modification. L'installateur fait partie de l'image de test de bureau, sous le nom « Installer Cannux », et il est testé sur des machines virtuelles; il n'est pas encore prêt pour installer Cannux sur un ordinateur dont vous dépendez. Les images sont provisoires, tirées de Tuque, en attendant les illustrations de l'installateur.

#### Description

[Calamares](https://calamares.io/) est l'installateur utilisé par de nombreuses distributions Linux. Ce dépôt produit `calamares-settings-cannux`, le paquet qui en fait l'installateur de Cannux : les étapes affichées, les réglages par défaut de Cannux, son image de marque et quelques scripts pour ce que Calamares ne fait pas seul avec une image live Debian.

#### Ce que fait l'installateur

- **Langue :** anglais ou français. Le fuseau horaire est Toronto par défaut; chacun choisit le sien sur la carte.
- **Clavier :** toutes les dispositions, y compris canadienne-française et canadienne multilingue.
- **Disque :** rien n'est choisi d'avance : effacer le disque, installer à côté, ou partitionner à la main. Les nouvelles installations ont une partition `/boot` de 1 Go et le reste pour le système, en ext4 avec un fichier d'échange.
- **Chiffrement :** coché par défaut; on le décoche pour s'en passer. LUKS2, qui protège la phrase de passe avec Argon2; elle est demandée une seule fois, sur l'écran de démarrage de Tuque. `/boot` ne contient que le noyau et l'initramfs et n'est pas chiffré, parce que GRUB ne peut pas déverrouiller LUKS2 (décision 0011). En partitionnement manuel, un système chiffré a besoin de sa propre partition `/boot`; l'installateur le vérifie avant de copier quoi que ce soit.
- **Compte :** le compte de la personne peut utiliser `sudo`; le compte root reste verrouillé, comme sur Debian sans mot de passe root. Les mots de passe ont au moins 8 caractères. « Me connecter automatiquement » évite l'écran de connexion.
- **Chargeur d'amorçage :** GRUB, pour les ordinateurs EFI (avec le démarrage sécurisé, grâce au shim et au GRUB signés de Debian) et BIOS.

**Rien n'est envoyé hors de l'ordinateur :** aucune vérification Internet, aucune recherche de position en ligne, et le journal d'installation n'est jamais téléversé. L'installateur fonctionne sans réseau. Le système installé ne garde aucun outil de la session live.

Sur les ordinateurs EFI, GRUB est installé dans le dossier EFI `debian` : le GRUB signé de Debian, nécessaire au démarrage sécurisé, a ce nom intégré. Le menu de démarrage affiche quand même Cannux.

#### Le diaporama et sa traduction

Le diaporama affiché pendant l'installation (`calamares/branding/cannux/show.qml`) est écrit en anglais, chaque texte étant marqué avec `qsTr()`. Le français est dans `calamares/branding/cannux/lang/calamares-cannux_fr.ts`, compilé en fichier `.qm` à la construction du paquet. Calamares affiche le diaporama dans la langue choisie à la première page. Quand vous modifiez ou ajoutez du texte dans `show.qml`, mettez aussi à jour le fichier `.ts` : `tests/check-config.py` échoue s'il manque une traduction.

#### Ce que cannux-live doit fournir

Le paquet `calamares-settings-cannux` (qui installe Calamares, `cryptsetup-initramfs` et les programmes GRUB), et un bureau pour lancer Calamares. Le paquet fournit son propre lanceur, `install-cannux`, qui lance Calamares comme Debian le fait dans ses images live, ajoute « Installer Cannux » au menu et en premier dans la barre des tâches, et empêche le verrouillage de l'écran pendant l'installation. Il faut aussi, pour installer sans réseau, les paquets `grub-efi-amd64`, `grub-efi-amd64-signed`, `shim-signed` et `grub-pc` dans l'archive de paquets du support live (`config/package-lists/*.list.binary`).

#### Contribuer

Les contributions sont les bienvenues. Veuillez lire le [guide de contribution](https://github.com/cannux/.github/blob/main/CONTRIBUTING.md) et la [politique de sécurité](https://github.com/cannux/.github/blob/main/SECURITY.md) et respecter le [code de conduite](https://github.com/cannux/.github/blob/main/CODE_OF_CONDUCT.md). Toutes les validations (commits) doivent être signées.

#### Licence

[Licence publique générale GNU v3.0](LICENCE). Les images de Tuque dans `calamares/branding/cannux/` viennent de [cannux-artwork](https://github.com/cannux/cannux-artwork), sous licence CC BY-SA 4.0.

</details>

<p align="center"><sub>Part of <a href="https://cannux.ca/">Cannux</a>, a community-run sovereign Canadian Linux distribution · Not affiliated with the Government of Canada</sub></p>
