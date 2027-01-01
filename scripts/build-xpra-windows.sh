#!/usr/bin/env bash
# scripts/build-xpra-windows.sh: builds the xpra client for Windows from source,
# for networks that block xpra.org. Without sound, printing and webcam support.
#
# Run it on Windows in an up-to-date "MSYS2 UCRT64" shell, in an empty folder. It
# needs msys2.org and PyPI, no administrator rights, and leaves a portable ZIP in
# that folder. See docs/provisioning/xpra-remote-gui.md.
set -euo pipefail

# Same version and checksum as in ansible/roles/xpra/defaults/main.yml. The repairs
# below are made for this version.
version=7.0.3
sha256=d62e75b3ede6c0a014f52bf8b7f0cbc6b98b910c634773780d240f25be9f2e74

packages=(
  # Build
  gcc pkgconf cython python python-setuptools python-cx-freeze
  # Windows, menus and dialogs
  gtk3 glib-networking python-gobject python-cairo python-comtypes python-pyvda
  python-pyopengl python-pyopengl-accelerate python-setproctitle
  # Pictures and compression
  libjpeg-turbo libvpx libwebp libyuv lz4 openh264 python-pillow xxhash
  # Connection
  python-appdirs python-bcrypt python-certifi python-cffi python-cryptography
  python-decorator python-idna python-paramiko python-pysocks
)

if [[ ${MSYSTEM:-} != UCRT64 ]]; then
  echo "Run this in the MSYS2 UCRT64 shell." >&2
  exit 1
fi

pacman -S --needed --noconfirm zip "${packages[@]/#/$MINGW_PACKAGE_PREFIX-}"

# An archive that is already in this folder is used as it is.
archive=xpra-$version.tar.gz
if [[ ! -f $archive ]]; then
  curl -fL -o "$archive.part" "https://files.pythonhosted.org/packages/source/x/xpra/$archive"
  mv "$archive.part" "$archive"
fi
if ! echo "$sha256  $archive" | sha256sum -c; then
  echo "Delete $archive and try again." >&2
  exit 1
fi

rm -rf "xpra-$version"
tar xf "$archive"
cd "xpra-$version"

python - <<'EOF'
from pathlib import Path


def repair(name, old, new):
    path = Path(name)
    text = path.read_text(encoding="utf-8")
    if text.count(old) != 1:
        raise SystemExit(f"{name} has changed, this repair no longer fits: {old!r}")
    path.write_text(text.replace(old, new), encoding="utf-8", newline="\n")


# A release archive has no git revision, and Windows does not start a program
# whose version is "7.0.3.unknown".
repair("fs/bin/add_build_info.py", '"REVISION": "unknown"', '"REVISION": 0')

# The H.264 decoder needs h264_util, but the packaging does not notice that.
repair("setup.py", 'append("xpra.codecs.vacommon")',
       'extend(["xpra.codecs.vacommon", "xpra.codecs.h264_util"])')

# The light build removes these modules again, so they need not be installed.
repair("setup.py", '        "pyu2f",\n        "fido2",\n        "scramp",\n', "")

# The client ignores "audio = no" and does not start without the sound modules.
load_client = "            from xpra.client.win32.client import make_client as make_win32_client\n"
repair("xpra/scripts/main.py", load_client,
       "            from xpra.client.base.features import set_client_features\n"
       "            set_client_features(opts)\n" + load_client)
EOF

# The archive on PyPI lacks the sources of mf_decoder and mf_encoder.
off=""
for feature in audio gstreamer webcam mdns quic mf_decoder mf_encoder; do
  off+=" --without-$feature"
done
python packaging/MSWindows/BUILD.py --light --no-printing --no-verpatch --no-sbom \
  --no-exe --no-run --no-msi --no-sign --build-args="$off"

# Stop here if Windows does not start the result or a picture decoder is missing.
dist/Xpra_cmd.exe --version
decoders=$(dist/Xpra_cmd.exe encoding | grep -cE 'dec_(jpeg|openh264|vpx|webp) .*: lib' || true)
if [[ $decoders != 4 ]]; then
  echo "A picture decoder is missing. Build logs: $PWD/packaging/MSWindows/*.log" >&2
  exit 1
fi

zip=(Xpra-Light-*.zip)
mv "${zip[0]}" ..
cd ..
rm -rf "xpra-$version"
echo "Done: $(cygpath -w "$PWD/${zip[0]}")"
