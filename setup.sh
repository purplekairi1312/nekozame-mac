#!/bin/bash
# nekozame-mac setup. run it again any
# time: what's done stays done, and it updates what it installed.
#   on for everyone: AeroSpace and the shortcuts, the bar, the catshark
#   wallpaper, the nekozame theme, Zen with the privacy extensions, Doom Emacs as
#   $EDITOR, fastfetch, Tailscale and Moonlight, and the nekozame theme in
#   Discord and Bitwig when they're installed
#   asked: evil mode or another editor, music production, emulation, Helium
# your own configs are kept: where you have one, nekozame's isn't put in its place.
# (macOS's bash is 3.2: nothing newer in here)
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
SHARE="$HOME/.local/share/nekozame"
OS=https://raw.githubusercontent.com/purplekairi1312/nekozame-os/main
THEME=https://raw.githubusercontent.com/purplekairi1312/nekozame-theme/main/themes
# renovate: datasource=git-refs depName=https://github.com/mogenson/PaperWM.spoon
PAPERWM=630411e7f1401fa124cc5fe7cad3ee562e328624
mkdir -p "$SHARE" "$HOME/.local/bin" "$HOME/.config"

# homebrew where it installs itself, even from a shell that didn't read your profile (ssh host cmd)
for b in /opt/homebrew/bin /usr/local/bin; do
    [ -x "$b/brew" ] && case ":$PATH:" in *":$b:"*) ;; *) PATH="$b:$PATH" ;; esac
done
export PATH
command -v brew >/dev/null || { echo "install homebrew first: https://brew.sh" >&2; exit 1; }
echo "installing what nekozame-mac uses (brew bundle)..."
# newer homebrew only installs from taps you trust: sketchybar's, emacs-plus's, aerospace's
for t in felixkratz/formulae d12frosted/emacs-plus nikitabobko/tap; do
    brew tap -q "$t"
    brew trust "$t" 2>/dev/null || true  # (older homebrew has no trust: nothing to do)
done
# a login agent (re)started: stopped first if it runs, then started, again while macOS is
# still letting go of the old one (it says "Input/output error" until then)
start_agent() {  # start_agent LABEL PLIST
    launchctl bootout "gui/$(id -u)/$1" 2>/dev/null || true
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        launchctl bootstrap "gui/$(id -u)" "$2" 2>/dev/null && return 0
        sleep 1
    done
    echo "  · couldn't start $1: log out and back in, and it starts" >&2
}
# a new emacs while its daemon runs: macOS kills the daemon's restart over the old
# build's signature, and emacs won't open. so the daemon stops for the update
EMACS_AGENT="$HOME/Library/LaunchAgents/com.nekozame.emacs.plist"
emacs_paused=
if launchctl list com.nekozame.emacs >/dev/null 2>&1 &&
    brew outdated --cask --greedy --quiet | grep -q 'emacs-plus-app'; then
    launchctl bootout "gui/$(id -u)/com.nekozame.emacs"
    emacs_paused=1
fi
brew bundle --file="$HERE/Brewfile"
[ -z "$emacs_paused" ] || start_agent com.nekozame.emacs "$EMACS_AGENT"

pink() { gum style --foreground "#ffc0e5" --bold "$*"; }
step() { echo; pink "▸ $*"; }
ask() { gum confirm --default="${2:-true}" "$1"; }
ok() { echo "  ✓ $*"; }
# link FILE into place unless something else is there already: a file, or a
# link of your own (dotfiles), stays. only links nekozame made are replaced
place() {  # place SOURCE TARGET
    local now; now=$(readlink "$2" 2>/dev/null || true)
    if [ ! -e "$2" ] && [ ! -L "$2" ] || [[ "$now" == "$SHARE"* || "$now" == "$HERE"* ]]; then
        mkdir -p "$(dirname "$2")"; ln -sfn "$1" "$2"; ok "${2/#$HOME/~}"
    else echo "  · ${2/#$HOME/~} is yours, kept"; fi
}
fetch() { curl -fsSL -o "$2" "$1"; }  # fetch URL FILE

gum style --border rounded --border-foreground "#ffc0e5" --padding "0 2" \
    "nekozame-mac 🦈" "" "the defaults are already picked: press enter to keep them."

step "Windows: AeroSpace"
mkdir -p "$HOME/.config/nekozame"
[ -s "$HOME/.config/nekozame/wm" ] || echo aerospace > "$HOME/.config/nekozame/wm"
place "$HERE/aerospace/aerospace.toml" "$HOME/.config/aerospace/aerospace.toml"
# separate spaces per screen (macOS's default): fullscreen on one screen no longer blanks
# the other one. aerospace keeps its own workspaces, so it doesn't need one set of spaces
defaults write com.apple.spaces spans-displays -bool false
# Ctrl+Cmd+drag moves a window from anywhere on it, not just the title bar
defaults write -g NSWindowShouldDragOnGesture -bool true
# no window animations: macOS would animate every move AeroSpace makes, so windows
# slide around when it shows and hides them (apps pick it up when they restart)
defaults write -g NSAutomaticWindowAnimationsEnabled -bool false
open -g -a AeroSpace
# PaperWM (scrolling tiling) is ready for when hammerspoon reads macOS 27's spaces

if [ -d "$HOME/.hammerspoon/Spoons/PaperWM.spoon/.git" ]; then
    git -C "$HOME/.hammerspoon/Spoons/PaperWM.spoon" fetch -q origin
else
    git clone -q https://github.com/mogenson/PaperWM.spoon "$HOME/.hammerspoon/Spoons/PaperWM.spoon"
fi
git -C "$HOME/.hammerspoon/Spoons/PaperWM.spoon" checkout -q "$PAPERWM"
if [ ! -e "$HOME/.hammerspoon/init.lua" ]; then
    # yours to add to: nekozame's part is loaded from here
    printf -- '-- nekozame-mac: the shortcuts. add your own below.\ndofile("%s/hammerspoon/init.lua")\n' "$HERE" \
        > "$HOME/.hammerspoon/init.lua"
    ok "~/.hammerspoon/init.lua"
else
    grep -q "nekozame-mac" "$HOME/.hammerspoon/init.lua" && ok "~/.hammerspoon/init.lua" \
        || echo "  · ~/.hammerspoon/init.lua is yours: add  dofile(\"$HERE/hammerspoon/init.lua\")  to it"
fi
# PaperWM needs spaces to stay in order (macOS reorders them by recent use otherwise)
defaults write com.apple.dock mru-spaces -bool false && killall Dock
defaults write org.hammerspoon.Hammerspoon MJShowMenuIconKey -bool false
open -g -a Hammerspoon
echo "  Hammerspoon needs Accessibility: System Settings → Privacy & Security → Accessibility"

step "The bar (SketchyBar), over the macOS menu bar"
place "$HERE/sketchybar" "$HOME/.config/sketchybar"
# the menu bar stays shown and the bar covers it: hidden, it would pop out (and back)
# at the top edge
osascript -e 'tell application "System Events" to set autohide menu bar of dock preferences to false' >/dev/null
brew services restart sketchybar >/dev/null && ok "running"

step "cava on the bar"
"$HERE/cava/install.sh"
ok "it reads a copy of what's playing: your audio isn't changed. allow it once when macOS asks"

step "The catshark wallpaper"
swiftc -O -suppress-warnings -o "$HOME/.local/bin/nekozame-wallpaper" "$HERE/wallpaper/main.swift"
# the loop closest to the main screen's shape, in a format macOS plays: prores
# 4444 keeps every pixel of the pixel art
read -r W H < <(osascript -l JavaScript -e 'ObjC.import("AppKit"); var f = $.NSScreen.mainScreen.frame; var s = $.NSScreen.mainScreen.backingScaleFactor; (f.size.width*s) + " " + (f.size.height*s)')
best=$(python3 -c "
r = $W / $H
a = {'21x9': 21/9, '32x9': 32/9, '16x9': 16/9, '16x10': 16/10, '3x2': 3/2, '4x3': 4/3, '5x4': 5/4}
print(min(a, key=lambda k: abs(a[k] - r)))")
VARIANT=$(gum choose --header "Wallpaper: the nekozame logo on it, small, big or none (just the catshark)" --selected=small small big none)
tmp=$(mktemp -d)
fetch "$OS/system_files/usr/share/backgrounds/nekozame/$VARIANT-$best.mkv" "$tmp/loop.mkv"
ffmpeg -v error -y -i "$tmp/loop.mkv" -c:v prores_ks -profile:v 4444 -pix_fmt yuv444p10le -vendor apl0 "$SHARE/wallpaper.mov"
rm -rf "$tmp"
AGENT="$HOME/Library/LaunchAgents/com.nekozame.wallpaper.plist"
cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>com.nekozame.wallpaper</string>
  <key>ProgramArguments</key><array><string>$HOME/.local/bin/nekozame-wallpaper</string><string>$SHARE/wallpaper.mov</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
</dict></plist>
PLIST
start_agent com.nekozame.wallpaper "$AGENT" && ok "$VARIANT, $best (a ${W%.*}x${H%.*} screen)"

step "The nekozame theme"
mkdir -p "$SHARE/theme"
fetch "$THEME/ghostty/nekozame" "$SHARE/theme/ghostty"
fetch "$THEME/cava/config" "$SHARE/theme/cava"
fetch "$THEME/emacs/nekozame-theme.el" "$SHARE/theme/nekozame-theme.el"
fetch "$THEME/btop/nekozame.theme" "$SHARE/theme/btop.theme"
fetch "$OS/system_files/usr/share/nekozame-os/emacs/banner.png" "$SHARE/theme/banner.png"
mkdir -p "$SHARE/theme/zen" "$SHARE/theme/web"
fetch "$THEME/zen/userChrome.css" "$SHARE/theme/zen/userChrome.css"
fetch "$THEME/zen/userContent.css" "$SHARE/theme/zen/userContent.css"
fetch "$THEME/darkreader/nekozame.json" "$SHARE/theme/web/nekozame-darkreader.json"
fetch "$THEME/improvedtube/nekozame.json" "$SHARE/theme/web/nekozame-improvedtube.json"
place "$SHARE/theme/ghostty" "$HOME/.config/ghostty/themes/nekozame"
# cmd+t: a new window instead of a tab (windows tile; macOS's native tabs don't)
[ -e "$HOME/.config/ghostty/config" ] || printf 'theme = nekozame\nfont-family = "JetBrainsMono Nerd Font Mono"\nkeybind = cmd+t=new_window\n' > "$HOME/.config/ghostty/config"
place "$SHARE/theme/cava" "$HOME/.config/cava/config"
place "$SHARE/theme/btop.theme" "$HOME/.config/btop/themes/nekozame.theme"
# btop only writes its config on first quit: until then, it'd use its default colours
[ -e "$HOME/.config/btop/btop.conf" ] || printf 'color_theme = "nekozame"\ntheme_background = true\n' > "$HOME/.config/btop/btop.conf"
place "$HERE/yazi/theme.toml" "$HOME/.config/yazi/theme.toml"
# macOS itself, as far as it lets you: dark, pink buttons, sidebar icons and
# selections, Pretty in Pink behind selected text, and every icon tinted purple
# (finder and the dock now; menus and other apps when they restart or you log in again)
defaults write -g AppleInterfaceStyle -string Dark
defaults write -g AppleAccentColor -int 6
defaults write -g AppleHighlightColor -string "1.000000 0.752941 0.898039 Other"
defaults write -g AppleIconAppearanceTheme -string TintedLight
defaults write -g AppleIconAppearanceTintColor -string Other
defaults write -g AppleIconAppearanceCustomTintColor -string "0.779682 0.384318 0.887264 1.000000"
# finder: columns, folders first, every file (dotfiles too) and where you are: the
# path in the title and the bar under it, items and free space in the one below.
# searching looks in the folder you're in. type / or ~ in a window to go to a path
defaults write com.apple.finder FXPreferredViewStyle -string clmv
defaults write com.apple.finder _FXSortFoldersFirst -bool true
defaults write com.apple.finder AppleShowAllFiles -bool true
defaults write com.apple.finder _FXShowPosixPathInTitle -bool true
defaults write com.apple.finder ShowPathbar -bool true
defaults write com.apple.finder ShowStatusBar -bool true
defaults write com.apple.finder FXDefaultSearchScope -string SCcf
# no drive icons over the wallpaper (they're in the sidebar), and no .DS_Store
# files left on network shares and USB drives
for d in HardDrives ExternalHardDrives RemovableMedia MountedServers; do
    defaults write com.apple.finder "Show${d}OnDesktop" -bool false
done
# nothing on the desktop: its files stay in the Desktop folder (Finder's sidebar), and
# clicking the wallpaper doesn't push the windows away
defaults write com.apple.finder CreateDesktop -bool false
defaults write com.apple.WindowManager EnableStandardClickToShowDesktop -bool false
defaults write com.apple.desktopservices DSDontWriteNetworkStores -bool true
defaults write com.apple.desktopservices DSDontWriteUSBStores -bool true
# control center's music recognition in the menu bar (under the bar): its shazam
# button presses it
defaults -currentHost write com.apple.controlcenter MusicRecognition -int 18
killall ControlCenter 2>/dev/null || true
killall Finder Dock 2>/dev/null || true
ok "macOS in nekozame colours, and finder"

step "Fonts: the bar's and code's (all Nerd Fonts)"
if [ -s "$HOME/.config/nekozame/fonts" ]; then
    ok "set (change them: $HERE/fonts/setup.sh)"
else
    "$HERE/fonts/setup.sh" || true
fi

step "fastfetch, with the bubble logo"
mkdir -p "$SHARE/fastfetch"
fetch "$OS/system_files/usr/share/nekozame-os/fastfetch/logo.png" "$SHARE/fastfetch/logo.png"
fetch "$OS/system_files/usr/share/nekozame-os/fastfetch/logo-color.txt" "$SHARE/fastfetch/logo-color.txt"
sed "s|@SHARE@|$SHARE|g" "$HERE/fastfetch/config.jsonc" > "$SHARE/fastfetch/config.jsonc"
place "$SHARE/fastfetch/config.jsonc" "$HOME/.config/fastfetch/config.jsonc"

step "Zen, ready for privacy"
# nekozame's privacy settings, as zen's macOS preferences (it reads its
# policies from there). merged in: zen's other preferences stay
pol=$(mktemp)
fetch "$OS/system_files/usr/share/nekozame-os/zen/policies/policies.json" "$pol"
defaults export app.zen-browser.zen "$pol.old" 2>/dev/null || rm -f "$pol.old"
python3 - "$pol" <<'PY'
import json, os, plistlib, sys
p = sys.argv[1]
prefs = plistlib.load(open(p + ".old", "rb")) if os.path.exists(p + ".old") else {}
prefs.update(json.load(open(p))["policies"])
prefs["EnterprisePoliciesEnabled"] = True
plistlib.dump(prefs, open(p + ".plist", "wb"))
PY
defaults import app.zen-browser.zen "$pol.plist" && rm -f "$pol" "$pol.old" "$pol.plist"
ok "dark reader, ublock origin, privacy badger, libredirect, consent-o-matic, duckduckgo, https-only"
# the nekozame look: see-through toolbars, and pages in nekozame (with dark
# reader; github and youtube in their own colours). zen makes its profile on
# its first start: run this again after that if there's none yet
found=""
for prof in "$HOME/Library/Application Support/zen/Profiles"/*/; do
    [ -f "$prof/prefs.js" ] || continue
    found=1
    place "$SHARE/theme/zen/userChrome.css" "$prof/chrome/userChrome.css"
    # userContent.css is read by zen's sandboxed page processes, which can't follow a
    # link out of the profile: a copy (updated when it's nekozame's own)
    uc="$prof/chrome/userContent.css"
    if [ -L "$uc" ] || [ ! -e "$uc" ] || grep -qs "nekozame for web pages" "$uc"; then
        rm -f "$uc"; cp "$SHARE/theme/zen/userContent.css" "$uc"; ok "${uc/#$HOME/~}"
    else echo "  · ${uc/#$HOME/~} is yours, kept"; fi
    for pref in toolkit.legacyUserProfileCustomizations.stylesheets browser.tabs.allow_transparent_browser; do
        grep -qs "\"$pref\"" "$prof/user.js" || echo "user_pref(\"$pref\", true);" >> "$prof/user.js"
    done
    # sites send their light look, which dark reader turns nekozame (over an old
    # dark setting of yours, which would leave sites in their own black)
    grep -qs 'prefers-color-scheme.content-override' "$prof/user.js" \
        || echo 'user_pref("layout.css.prefers-color-scheme.content-override", 1);' >> "$prof/user.js"
done
[ -n "$found" ] || echo "  · open Zen once, then run this again for the nekozame look"
# dark reader and improvedtube only take their settings from an import
cp "$SHARE/theme/web/"*.json "$HOME/Downloads/"
echo "  in Zen, import from ~/Downloads (just once):"
echo "    Dark Reader: Settings → Advanced → Import Settings → nekozame-darkreader.json"
echo "    ImprovedTube (YouTube): Settings → Backup & Reset → Import settings → nekozame-improvedtube.json"

step "Editor: Doom Emacs"
mkdir -p "$HOME/.config/nekozame"
if [ -x "$HOME/.config/emacs/bin/doom" ]; then
    ok "doom emacs"
elif [ -s "$HOME/.config/nekozame/editor" ]; then
    ok "$(cat "$HOME/.config/nekozame/editor")"
else
    DOOM="Doom Emacs (emacs keys)"; EVIL="Doom Emacs with evil mode (vim keys)"; OWN="Another editor"
    choice=$(gum choose --header "Your editor (\$EDITOR):" --selected="$DOOM" "$DOOM" "$EVIL" "$OWN")
    case "$choice" in
        "$OWN")
            pick=$(gum choose --header "Which one?" neovim helix micro nano "something else")
            case "$pick" in
                neovim) brew install neovim; echo nvim > "$HOME/.config/nekozame/editor" ;;
                helix) brew install helix; echo hx > "$HOME/.config/nekozame/editor" ;;
                micro) brew install micro; echo micro > "$HOME/.config/nekozame/editor" ;;
                nano) echo nano > "$HOME/.config/nekozame/editor" ;;
                *) gum input --placeholder "the command" > "$HOME/.config/nekozame/editor" ;;
            esac ;;
        *)
            if [ "$choice" = "$EVIL" ]; then evil=on; else evil=off; fi
            fresh=""; [ -e "$HOME/.config/doom" ] || fresh=1
            git clone -q --depth 1 https://github.com/doomemacs/doomemacs "$HOME/.config/emacs"
            "$HOME/.config/emacs/bin/doom" install --force
            if [ -n "$fresh" ]; then
                sed -i '' "s|^(setq doom-theme 'doom-one)|(add-to-list 'custom-theme-load-path \"$SHARE/theme/\")\\
(setq doom-theme 'nekozame)\\
(setq fancy-splash-image \"$SHARE/theme/banner.png\")|" "$HOME/.config/doom/config.el"
                [ "$evil" = on ] || sed -i '' 's/^\( *\)(evil +everywhere)/\1;;(evil +everywhere)/' "$HOME/.config/doom/init.el"
                "$HOME/.config/emacs/bin/doom" sync
            fi
            ok "doom emacs (evil $evil)" ;;
    esac
fi
# the emacs daemon, always running, so emacsclient opens instantly
if [ ! -s "$HOME/.config/nekozame/editor" ] && ! launchctl list | grep -q -E 'emacs'; then
    cat > "$HOME/Library/LaunchAgents/com.nekozame.emacs.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>com.nekozame.emacs</string>
  <key>ProgramArguments</key><array><string>/Applications/Emacs.app/Contents/MacOS/Emacs</string><string>--fg-daemon</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
</dict></plist>
PLIST
    start_agent com.nekozame.emacs "$HOME/Library/LaunchAgents/com.nekozame.emacs.plist"
fi
cp "$HERE/shell/nekozame.zsh" "$HOME/.config/nekozame/nekozame.zsh"
if ! grep -q "nekozame/nekozame.zsh" "$HOME/.zshrc" 2>/dev/null; then
    echo '[ -f ~/.config/nekozame/nekozame.zsh ] && source ~/.config/nekozame/nekozame.zsh' >> "$HOME/.zshrc"
fi
ok "\$EDITOR, fastfetch and cava set up in zsh"

step "Music: Tauon"
# not in homebrew: the signed build from its own releases
if [ -d /Applications/Tauon.app ] || [ -d /Applications/TauonMusicBox.app ]; then
    ok "tauon"
else
    tmp=$(mktemp -d)
    if fetch https://github.com/Taiko2k/Tauon/releases/latest/download/Tauon-signed.dmg "$tmp/tauon.dmg"; then
        hdiutil attach -quiet -nobrowse -mountpoint "$tmp/mnt" "$tmp/tauon.dmg" \
            && cp -R "$tmp/mnt/"*.app /Applications/ && ok "tauon"
        hdiutil detach -quiet "$tmp/mnt" 2>/dev/null || true
    fi
    rm -rf "$tmp"
fi
# the nekozame theme in its list; it's picked for you while tauon's on its own default
mkdir -p "$HOME/.local/share/TauonMusicBox/theme"
fetch "$THEME/tauon/nekozame.ttheme" "$SHARE/theme/tauon.ttheme"
place "$SHARE/theme/tauon.ttheme" "$HOME/.local/share/TauonMusicBox/theme/nekozame.ttheme"
if grep -qs '^theme-name = "Mindaro"' "$HOME/.local/share/TauonMusicBox/tauon.conf"; then
    sed -i '' 's/^theme-name = "Mindaro"/theme-name = "nekozame"/' "$HOME/.local/share/TauonMusicBox/tauon.conf"
fi

step "Tailscale and Moonlight"
ok "installed (open Tailscale to log in)"

step "Music production"
if ask "Set up music production? (DAWs and free plugins)" false; then
    gum choose --no-limit --header "Pick (tab), then enter:" \
        "bitwig-studio (proprietary · paid)" "reaper (proprietary · paid · free evaluation)" \
        "lmms (free software)" "surge-xt (free software synth)" "dexed (free software FM synth)" \
        "cardinal (free software modular)" "vcv-rack (free software modular)" \
        "iem-plugin-suite (free software spatial audio)" "blackhole-2ch (free software: route audio between apps)" \
        | while read -r p; do
            if [ -n "$p" ]; then brew install --cask "${p%% *}" || true; fi  # nothing picked: nothing to do
        done
fi

# the nekozame theme in apps that need a little patching for it. both are redone
# here after an app update replaces the patch
step "Heroic in nekozame"
HEROIC="$HOME/Library/Application Support/heroic"
if [ ! -d /Applications/Heroic.app ]; then
    echo "  · no Heroic here: if you get it, run this again for the nekozame theme in it"
elif [ ! -f "$HEROIC/config.json" ]; then
    echo "  · open Heroic once (it makes its settings), then run this again"
elif pgrep -x Heroic >/dev/null; then
    echo "  · Heroic is open: close it and run this again"
else
    fetch "$THEME/heroic/nekozame.css" "$SHARE/theme/heroic.css" &&
        python3 "$HERE/heroic/apply.py" "$HEROIC" "$SHARE/theme/heroic.css"
fi

step "Discord in nekozame (with Vencord)"
if [ -d /Applications/Discord.app ]; then
    VC="$HOME/Library/Application Support/Vencord"
    # newer Discord: /Applications/Discord.app is only a launcher, the real app is in
    # ~/Library/Application Support/discord/app-<version> (one folder per update)
    DAPP=/Applications/Discord.app
    if [ -f "$DAPP/Contents/Resources/launcher.conf" ]; then
        DAPP=$(ls -d "$HOME/Library/Application Support/discord"/app-*/Discord.app 2>/dev/null | sort -V | tail -1)
    fi
    if [ -n "$DAPP" ] && [ ! -f "$DAPP/Contents/Resources/_app.asar" ]; then
        # vencord goes into the official app; discord has to be closed for it
        osascript -e 'quit app "Discord"' 2>/dev/null || true
        tmp=$(mktemp -d)
        fetch https://github.com/Vendicated/VencordInstaller/releases/latest/download/VencordInstallerCli-darwin "$tmp/vencord"
        chmod +x "$tmp/vencord"
        "$tmp/vencord" -install -location "$DAPP" </dev/null >/dev/null
        rm -rf "$tmp"
    fi
    mkdir -p "$VC/themes" "$VC/settings"
    fetch "$THEME/discord/nekozame.theme.css" "$SHARE/theme/discord.theme.css"
    place "$SHARE/theme/discord.theme.css" "$VC/themes/nekozame.theme.css"
    # turned on, next to any other themes you have on
    python3 - "$VC/settings/settings.json" <<'PY'
import json, os, sys
p = sys.argv[1]
s = json.load(open(p)) if os.path.exists(p) else {}
t = s.setdefault("enabledThemes", [])
if "nekozame.theme.css" not in t:
    t.append("nekozame.theme.css")
json.dump(s, open(p, "w"), indent=4)
PY
    # after discord updates itself, vencord goes back in by itself (discord/vencord-watch).
    # macOS only lets a background job change another app if it has "App Management", and
    # that can only be given to an app, so the watcher runs inside a tiny app of its own.
    VAPP="$HOME/Applications/nekozame Vencord.app"
    mkdir -p "$HOME/Applications"
    # try: a failed run must not pop up an error box every 15 minutes
    osacompile -o "$VAPP" -e 'try' -e "do shell script \"/bin/bash '$HERE/discord/vencord-watch'\"" -e 'end try'
    defaults write "$VAPP/Contents/Info" LSUIElement -bool true
    plutil -convert xml1 "$VAPP/Contents/Info.plist"
    codesign --force --deep -s - "$VAPP" 2>/dev/null
    AGENT="$HOME/Library/LaunchAgents/com.nekozame.vencord.plist"
    cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>com.nekozame.vencord</string>
  <key>ProgramArguments</key><array><string>/usr/bin/open</string><string>-g</string><string>$VAPP</string></array>
  <key>WatchPaths</key><array><string>/Applications/Discord.app/Contents/Resources</string><string>$HOME/Library/Application Support/discord</string></array>
  <key>StartInterval</key><integer>900</integer>
  <key>RunAtLoad</key><true/>
</dict></plist>
PLIST
    start_agent com.nekozame.vencord "$AGENT"
    ok "vencord in discord, with the nekozame theme on, and back by itself after discord updates"
    echo "  · one click left: System Settings → Privacy & Security → App Management → + → ~/Applications/nekozame Vencord, switched on (without it macOS blocks the fix after updates)"
else
    echo "  · no Discord here: install it, then run this again for the nekozame theme in it"
fi

step "Bitwig in nekozame"
BW="/Applications/Bitwig Studio.app"
if [ -d "$BW" ]; then
    ver=$(defaults read "$BW/Contents/Info" CFBundleShortVersionString)
    brew list openjdk >/dev/null 2>&1 || brew install -q openjdk
    JAVA="$(brew --prefix openjdk)/bin/java"
    # the bitwig theme editor patches bitwig once per version, so it reads its colours
    # from ~/.bitwig-theme-editor (its newest build, pre-releases too: they keep up
    # with bitwig)
    jar=$(curl -fsSL https://api.github.com/repos/Berikai/bitwig-theme-editor/releases | python3 -c '
import json, sys
for r in json.load(sys.stdin):
    for a in r["assets"]:
        if a["name"].endswith(".jar"):
            print(a["browser_download_url"]); sys.exit()')
    fetch "$jar" "$SHARE/bitwig-theme-editor.jar"
    fetch "$THEME/bitwig/nekozame.bte" "$SHARE/theme/bitwig.bte"
    if pgrep -x "Bitwig Studio" >/dev/null; then
        echo "  · Bitwig is open: close it and run this again for the nekozame theme"
    else
        (cd "$SHARE" && "$JAVA" -jar bitwig-theme-editor.jar "$BW/Contents/Java/bitwig.jar" </dev/null >/dev/null)
        place "$SHARE/theme/bitwig.bte" "$HOME/.bitwig-theme-editor/versions/$ver/theme.bte"
        ok "bitwig $ver (again after bitwig updates: run this)"
    fi
else
    echo "  · no Bitwig here: if you get it, run this again for the nekozame theme in it"
fi

step "Emulation (optional)"
# your library, on this Mac or a NAS, the emulators you pick, and your saves synced with your
# other machines (emulation/setup.sh; once set up, it's updated every time)
if [ -s "$HOME/.config/nekozame/emulation.json" ] ||
    ask "Set up emulation? (your games on this Mac or a NAS, RetroArch, PCSX2, Dolphin, PPSSPP, saves synced)" false; then
    bash "$HERE/emulation/setup.sh"
fi

step "Helium (a second browser, optional)"
if ask "Install Helium? It gets the same extensions and settings as Zen" false; then
    # a Helium you installed yourself is used as it is
    [ -d /Applications/Helium.app ] || brew install --cask helium-browser
    # chromium on macOS only takes forced settings from a profile you approve
    python3 "$HERE/helium/profile.py" "$OS/system_files/etc/chromium/policies/managed/nekozame.json" "$SHARE/nekozame-helium.mobileconfig"
    open "$SHARE/nekozame-helium.mobileconfig"
    echo "  approve it in System Settings → General → Device Management (Profiles)"
fi

echo; pink "all set <3"
echo "  Option+Shift+/ shows the shortcuts. log out and back in once for everything."
