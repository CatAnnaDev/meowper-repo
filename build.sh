#!/bin/sh
set -eu

MZ="${MEOWPER_DIR:-$HOME/Downloads/meowper-zero}"
CK="${COCKPIT_DIR:-$HOME/Downloads/cockpit}"
REPO="$(cd "$(dirname "$0")" && pwd)"
BASE="https://catannadev.github.io/meowper-repo"
export IPHONEOS_DEPLOYMENT_TARGET=15.0

echo "building ios binaries"
( cd "$MZ" && cargo build --release -p meowper-app --target aarch64-apple-ios \
            && cargo build --release -p extensions --target aarch64-apple-ios )
( cd "$CK" && cargo build --release -p cockpit-app -p cockpit-launcher --target aarch64-apple-ios )

MZR="$MZ/target/aarch64-apple-ios/release"
CKR="$CK/target/aarch64-apple-ios/release"
rm -rf "$REPO/debs"; mkdir -p "$REPO/debs" "$REPO/assets" "$REPO/depictions"
STAGE="$(mktemp -d)"

M="$STAGE/meowper"; APP="$M/var/jb/Applications/Meowper.app"
mkdir -p "$APP/extensions" "$M/DEBIAN"
cp "$MZ/ios/Info.plist" "$MZ/ios/AppIcon60x60@2x.png" "$MZ/ios/AppIcon60x60@3x.png" "$APP/"
cp "$MZR/meowper-app" "$APP/meowper-app"
ldid -S"$MZ/ios/entitlements.plist" "$APP/meowper-app"
chmod 755 "$APP/meowper-app"
for rs in "$MZ"/extensions/src/bin/*.rs; do
  name="$(basename "$rs" .rs)"
  cp "$MZR/$name" "$APP/extensions/$name"
  ldid -S"$MZ/ios/entitlements.plist" "$APP/extensions/$name"
  chmod 755 "$APP/extensions/$name"
done
cat > "$M/DEBIAN/control" <<EOF
Package: dev.catanna.meowper
Name: Meowper Zero
Version: 0.1.0
Architecture: iphoneos-arm64
Maintainer: CatAnnaDev
Author: CatAnnaDev
Section: Utilities
Depends: firmware (>= 15.0)
Icon: $BASE/assets/meowper.png
Depiction: $BASE/
SileoDepiction: $BASE/depictions/meowper.json
Description: A Flipper-Zero-style toolbox for a jailbroken iPhone. Wi-Fi, Bluetooth, NFC, cellular, sensors, USB, the SoC and its buses, plus a terminal, with every tool a small Rust program.
EOF
cat > "$M/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
PROGRAMS=/var/jb/var/mobile/Library/Meowper/extensions
SRC=/var/jb/Applications/Meowper.app/extensions
mkdir -p "$PROGRAMS"; cd "$PROGRAMS"
for f in "$SRC"/*; do
  name=$(basename "$f")
  cp -f "$f" "./$name"; chmod 755 "./$name"
  "./$name" manifest > "./$name.json" 2>/dev/null || true
done
chown -R mobile:mobile /var/jb/var/mobile/Library/Meowper
uicache -p /var/jb/Applications/Meowper.app || true
exit 0
EOF
cat > "$M/DEBIAN/prerm" <<'EOF'
#!/bin/sh
rm -rf /var/jb/var/mobile/Library/Meowper/extensions 2>/dev/null || true
uicache -p /var/jb/Applications/Meowper.app 2>/dev/null || true
exit 0
EOF
chmod 755 "$M/DEBIAN/postinst" "$M/DEBIAN/prerm"

C="$STAGE/cockpit"; CAPP="$C/var/jb/Applications/Cockpit.app"
mkdir -p "$CAPP" "$C/var/jb/usr/libexec" "$C/var/jb/Library/LaunchDaemons" "$C/DEBIAN"
cp "$CK/ios/Info.plist" "$CAPP/Info.plist"
cp "$CKR/cockpit-app" "$CAPP/cockpit-app"
ldid -S"$CK/ios/entitlements.plist" "$CAPP/cockpit-app"
cp "$CKR/cockpit-launcher" "$C/var/jb/usr/libexec/cockpitd"
ldid -S"$CK/ios/launcher-entitlements.plist" "$C/var/jb/usr/libexec/cockpitd"
cp "$CK/ios/dev.catanna.cockpitd.plist" "$C/var/jb/Library/LaunchDaemons/"
chmod 755 "$CAPP/cockpit-app" "$C/var/jb/usr/libexec/cockpitd"
chmod 644 "$C/var/jb/Library/LaunchDaemons/dev.catanna.cockpitd.plist"
cat > "$C/DEBIAN/control" <<EOF
Package: dev.catanna.cockpit
Name: Cockpit
Version: 0.1.0
Architecture: iphoneos-arm64
Maintainer: CatAnnaDev
Author: CatAnnaDev
Section: Utilities
Depends: firmware (>= 15.0)
Icon: $BASE/assets/cockpit.png
Depiction: $BASE/
Description: Your Mac control panel, on the iPhone over USB: live gauges, media, shortcuts and macros, driven by a small on-device daemon.
EOF
cat > "$C/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
chmod 644 /var/jb/Library/LaunchDaemons/dev.catanna.cockpitd.plist
launchctl bootout system/dev.catanna.cockpitd 2>/dev/null || true
sleep 1
launchctl bootstrap system /var/jb/Library/LaunchDaemons/dev.catanna.cockpitd.plist || true
uicache -p /var/jb/Applications/Cockpit.app || true
exit 0
EOF
cat > "$C/DEBIAN/prerm" <<'EOF'
#!/bin/sh
launchctl bootout system/dev.catanna.cockpitd 2>/dev/null || true
exit 0
EOF
chmod 755 "$C/DEBIAN/postinst" "$C/DEBIAN/prerm"

dpkg-deb --root-owner-group -Zxz -b "$M" "$REPO/debs/dev.catanna.meowper_0.1.0_iphoneos-arm64.deb"
dpkg-deb --root-owner-group -Zxz -b "$C" "$REPO/debs/dev.catanna.cockpit_0.1.0_iphoneos-arm64.deb"
rm -rf "$STAGE"

cp "$MZ/ios/AppIcon60x60@3x.png" "$REPO/CydiaIcon.png"
cp "$MZ/ios/AppIcon60x60@3x.png" "$REPO/assets/meowper.png"
[ -f "$REPO/assets/cockpit.png" ] || cp "$MZ/ios/AppIcon60x60@3x.png" "$REPO/assets/cockpit.png"
touch "$REPO/.nojekyll"

cd "$REPO"
dpkg-scanpackages -m debs /dev/null > Packages 2>/dev/null
gzip -9kf Packages
xz -9kf Packages
{
  cat <<EOF
Origin: Meowper Zero Repo
Label: Meowper Zero Repo
Suite: stable
Version: 1.0
Codename: ios
Architectures: iphoneos-arm64
Components: main
Date: $(date -u '+%a, %d %b %Y %H:%M:%S UTC')
Description: Cockpit and Meowper Zero, by CatAnnaDev
EOF
  echo "MD5Sum:"
  for f in Packages Packages.gz Packages.xz; do printf ' %s %s %s\n' "$(md5 -q "$f")" "$(wc -c <"$f" | tr -d ' ')" "$f"; done
  echo "SHA256:"
  for f in Packages Packages.gz Packages.xz; do printf ' %s %s %s\n' "$(shasum -a256 "$f" | awk '{print $1}')" "$(wc -c <"$f" | tr -d ' ')" "$f"; done
} > Release

echo "done: $(ls debs)"
