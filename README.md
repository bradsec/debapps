# DebApps

```text

 ███████   ██████ ███████   ██████  ███████  ███████   ███████
 ███  ███ ███     ███  ███ ███  ███ ███  ███ ███  ███ ███
 ███  ███ █████   ███████  ████████ ███████  ███████   ██████
 ███  ███ ███     ███  ███ ███  ███ ███      ███           ███
 ███████   ██████ ███████  ███  ███ ███      ███      ███████

```

[![Licence](https://img.shields.io/badge/licence-MIT-blue)](LICENSE)
![Shell](https://img.shields.io/badge/shell-Bash-444)

Browse, check, install, update and remove 29 desktop apps on Debian-based systems.

## Requirements

Use Bash 5 on amd64. Install the helpers before opening the menu.

```sh
sudo apt-get install curl ca-certificates python3 gnupg desktop-file-utils xz-utils util-linux
```

## Installation

```sh
git clone https://github.com/bradsec/debapps.git
cd debapps
./debapps.sh
```

Review the local scripts before running them with sudo. The full checkout is required.
Missing scripts are no longer downloaded and executed as root.

## Quick start

```sh
./debapps.sh list
./debapps.sh check keepassxc
./debapps.sh install keepassxc
./debapps.sh update keepassxc
```

The list shows IDs, installation formats and managed status. A successful install
records the app in the invoking user's existing `~/.debapps_config`.

## Usage

Start with `./debapps.sh`. Browsing and source checks run as your user.
Install, update and remove invoke `sudo` for the selected operation. Enter
your password at the system prompt if asked. DebApps never reads or stores
it. Press Ctrl+C to cancel the prompt, then Enter to return to the menu.
A cached sudo session may skip the prompt. Starting the entire menu
with `sudo ./debapps.sh` still works.

Use arrows or j/k, Enter, or a number followed by Enter. Press q to go back
or quit.
Set `NO_COLOR=1` to disable colour. Category shortcuts such as
`bash src/noteapps.sh` still work.

```sh
./debapps.sh check
./debapps.sh update all
./debapps.sh remove keepassxc
```

Checks probe HTTPS endpoints, repository keys and indexes, or local APT
candidates. They do not authenticate package contents. A failed check or
operation returns 1. Invalid commands return 2.

In a terminal, progress updates in place. Source checks show the current URL
or local APT query. Long addresses are shortened to fit. Redirect output to
keep the full addresses and per-app results, for example `./debapps.sh check > checks.log`.

Updates refresh tracked apps, including reinstalling direct downloads when
versions match. APT handles Debian and vendor repositories. Chrome and Cursor
prefer their vendor APT feeds when indexed, otherwise they use the vendor deb.
New Tor installs prefer torbrowser-launcher. Existing Tor archives update
in place to preserve the profile. Other direct debs come from the projects'
release endpoints in [the catalog](src/app-manifest.sh).

The following apps use the configured APT repositories.

| Category | App IDs |
| --- | --- |
| Password managers | `keepassxc` |
| Messaging & email | `thunderbird` |
| Office | `libreoffice` |
| Multimedia | `audacity`, `kdenlive`, `obs-studio`, `vlc` |
| Graphics | `gimp`, `inkscape` |
| Networking | `qbittorrent` |

## Desktop integration and limitations

DebApps uses package-provided launchers and icons. AppImages get validated
application entries and bundled icons. Updates and removals clean up old
AppImage launchers with the original DebApps command and leave shared icons
in place. Postman uses a validated launcher and its archive icon when present.
Back up and move an older `/opt/Postman` aside before installing if it lacks
the `.debapps-managed` marker. DebApps refuses to replace or delete that tree.

Tor archives register as the invoking user.

Following [Debian Policy on desktop entries](https://www.debian.org/doc/debian-policy/ch-opersys.html#menus),
launchers target the applications menu. DebApps does not force shortcuts onto
the desktop. A desktop environment may hide entries or cache icons.

Removal asks for confirmation. For Audacity, GIMP, Kdenlive, KeePassXC,
LibreOffice, OBS Studio and VLC, DebApps checks which known components
APT would mark as newly unused and removes those too. Debian's OBS plugins
recommend VLC. Removing OBS Studio keeps VLC if it was manually installed
or another package still needs it. Other dependencies and configuration
files may remain.
Removing Tor deletes the archive profile under
`/opt/tor-browser`. Repository removal can also remove its configured key and
source files. DebApps keeps a keyring if another APT source references its path.
Review the catalog before changing a shared installation.

## Development

Edit [src/app-manifest.sh](src/app-manifest.sh) to change a release resolver,
package, group or repository. Check the affected ID and run the offline tests.

```sh
bash tests/smoke.sh
bash tests/archives.sh
bash tests/legacy.sh
bash tests/repository.sh
bash tests/terminal.sh
shellcheck debapps.sh src/*.sh tests/*.sh
```

## Support

If you find this useful, please consider starring the repository. It helps others discover the project. You can also show your support for the development of this project through [Ko-fi](https://ko-fi.com/bradsec).

[Report a problem](https://github.com/bradsec/debapps/issues) with your hardware and OS version.

## Credits and acknowledgements

The banner uses [TermBlock](https://github.com/bradsec/termblock) by bradsec, SIL Open Font License 1.1.

The [bundled icons](assets/images) represent the following projects. The repository does not identify the individual artists, their pages or the icon licences.

- [Bitwarden](https://github.com/bitwarden/clients) and [KeePassXC](https://github.com/keepassxreboot/keepassxc)
- [Joplin](https://github.com/laurent22/joplin), [Standard Notes](https://github.com/standardnotes/app) and [Obsidian](https://github.com/obsidianmd/obsidian-releases)

## Licence

[MIT License](LICENSE)
