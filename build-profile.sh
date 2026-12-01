#!/usr/bin/env bash
set -euo pipefail

P=profile
A=$P/airootfs
SKEL=$A/etc/skel
XF=$SKEL/.config/xfce4

# ---------- 1. Identity ----------
sed -i 's|^iso_name=.*|iso_name="phantom"|' $P/profiledef.sh
sed -i 's|^iso_label=.*|iso_label="PHANTOM_$(date +%Y%m)"|' $P/profiledef.sh
sed -i 's|^iso_publisher=.*|iso_publisher="Phantom OS"|' $P/profiledef.sh
sed -i 's|^iso_application=.*|iso_application="Phantom OS Live"|' $P/profiledef.sh
sed -i '/^file_permissions=(/a\  ["/etc/sudoers.d/10-phantom"]="0:0:440"' $P/profiledef.sh

echo phantom > $A/etc/hostname
cat > $A/etc/os-release <<'EOF'
NAME="Phantom OS"
PRETTY_NAME="Phantom OS"
ID=phantom
ID_LIKE=arch
BUILD_ID=rolling
ANSI_COLOR="38;2;124;108;240"
EOF

# ---------- 2. Boot menu: names, quiet splash, short timeout ----------
for f in $P/syslinux/*.cfg $P/grub/*.cfg $P/efiboot/loader/entries/*.conf; do
  [ -f "$f" ] || continue
  sed -i 's/archisobasedir=%INSTALL_DIR%/archisobasedir=%INSTALL_DIR% quiet splash loglevel=3/g; s/Arch Linux/Phantom OS/g' "$f"
  sed -i 's/^TIMEOUT .*/TIMEOUT 30/; s/^set timeout=.*/set timeout=3/' "$f"
done
[ -f $P/efiboot/loader/loader.conf ] && sed -i 's/^timeout .*/timeout 3/' $P/efiboot/loader/loader.conf || true

# ---------- 3. Packages ----------
cat >> $P/packages.x86_64 <<'EOF'
xorg-server
xf86-input-libinput
mesa
xfce4-panel
xfce4-session
xfce4-settings
xfdesktop
xfwm4
thunar
thunar-volman
gvfs
xfce4-terminal
xfce4-whiskermenu-plugin
xfce4-pulseaudio-plugin
xfce4-notifyd
xfce4-power-manager
xfce4-appfinder
mousepad
lightdm
lightdm-gtk-greeter
plymouth
arc-gtk-theme
papirus-icon-theme
noto-fonts
ttf-dejavu
firefox
networkmanager
network-manager-applet
pipewire
pipewire-pulse
wireplumber
pavucontrol
sudo
zram-generator
earlyoom
EOF

# ---------- 4. Plymouth: hook + theme + assets ----------
HOOKCONF=$A/etc/mkinitcpio.conf.d/archiso.conf
if [ -f "$HOOKCONF" ]; then
  sed -i 's/ udev / udev plymouth /' "$HOOKCONF"
else
  echo "WARNING: $HOOKCONF not found, Plymouth hook not added" >&2
fi

T=$A/usr/share/plymouth/themes/phantom
mkdir -p $T $A/etc/plymouth $A/usr/share/backgrounds $A/usr/share/pixmaps

cat > $A/etc/plymouth/plymouthd.conf <<'EOF'
[Daemon]
Theme=phantom
ShowDelay=0
EOF

cat > $T/phantom.plymouth <<'EOF'
[Plymouth Theme]
Name=Phantom
Description=Phantom OS boot splash
ModuleName=script

[script]
ImageDir=/usr/share/plymouth/themes/phantom
ScriptFile=/usr/share/plymouth/themes/phantom/phantom.script
EOF

cat > $T/phantom.script <<'EOF'
Window.SetBackgroundTopColor(0.043, 0.043, 0.078);
Window.SetBackgroundBottomColor(0.043, 0.043, 0.078);

w = Window.GetWidth();
h = Window.GetHeight();

logo.image = Image("logo.png");
logo.sprite = Sprite(logo.image);
logo.sprite.SetPosition(w / 2 - logo.image.GetWidth() / 2, h / 2 - logo.image.GetHeight() / 2 - h * 0.06, 10);

dot.image = Image("dot.png");
N = 6;
for (i = 0; i < N; i++) {
  dot.sprite[i] = Sprite(dot.image);
}

cx = w / 2;
cy = h * 0.74;
R = 22;
step = 0;

fun refresh_callback() {
  step++;
  for (k = 0; k < N; k++) {
    a = step * 0.12 - k * 0.28;
    dot.sprite[k].SetPosition(cx + R * Math.Cos(a) - 7, cy + R * Math.Sin(a) - 7, 20);
    dot.sprite[k].SetOpacity(1 - k / N);
  }
}
Plymouth.SetRefreshFunction(refresh_callback);
EOF

# ---------- 5. Generated art: logo, spinner dot, wallpaper, start icon ----------
python3 - "$T" "$A" <<'PY'
import sys
from PIL import Image, ImageDraw, ImageFont
T, A = sys.argv[1], sys.argv[2]

def ghost(size, fg, eye):
    S = 4
    w = size * S
    im = Image.new("RGBA", (w, w), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    u = w / 100
    d.pieslice([18*u, 13*u, 82*u, 77*u], 180, 360, fill=fg)
    pts = [(18,45),(82,45),(82,90),(70,80),(60,90),(50,80),(40,90),(30,80),(18,90)]
    d.polygon([(x*u, y*u) for x, y in pts], fill=fg)
    for ex in (39, 61):
        d.ellipse([(ex-5.5)*u, (45-5.5)*u, (ex+5.5)*u, (45+5.5)*u], fill=eye)
    return im.resize((size, size), Image.LANCZOS)

def font(sz):
    for p in ("/usr/share/fonts/TTF/DejaVuSans.ttf", "/usr/share/fonts/noto/NotoSans-Regular.ttf"):
        try:
            return ImageFont.truetype(p, sz)
        except Exception:
            pass
    return ImageFont.load_default()

BG = (11, 11, 20, 255)

logo = Image.new("RGBA", (420, 340), (0, 0, 0, 0))
logo.alpha_composite(ghost(220, (245, 245, 250, 255), BG), (100, 0))
d = ImageDraw.Draw(logo)
f = font(34)
text, gap = "PHANTOM", 12
widths = [d.textlength(c, font=f) for c in text]
x = (420 - (sum(widths) + gap * (len(text) - 1))) / 2
for c, cw in zip(text, widths):
    d.text((x, 260), c, font=f, fill=(210, 210, 225, 255))
    x += cw + gap
logo.save(T + "/logo.png")

S = 4
dot = Image.new("RGBA", (14 * S, 14 * S), (0, 0, 0, 0))
ImageDraw.Draw(dot).ellipse([0, 0, 14 * S - 1, 14 * S - 1], fill=(255, 255, 255, 255))
dot.resize((14, 14), Image.LANCZOS).save(T + "/dot.png")

W, H = 192, 108
base = Image.new("RGB", (W, H))
px = base.load()
for yy in range(H):
    for xx in range(W):
        fx, fy = xx / W, yy / H
        g1 = max(0.0, 1 - ((fx - 0.2) ** 2 + (fy - 0.15) ** 2) ** 0.5 / 0.75)
        g2 = max(0.0, 1 - ((fx - 0.85) ** 2 + (fy - 0.8) ** 2) ** 0.5 / 0.65)
        r = 16 + 59 * g1 + 11 * g2
        g = 16 + 47 * g1 + 90 * g2
        b = 28 + 156 * g1 + 110 * g2
        px[xx, yy] = (int(min(r, 255)), int(min(g, 255)), int(min(b, 255)))
wall = base.resize((1920, 1080), Image.BICUBIC).convert("RGBA")
gh = ghost(460, (255, 255, 255, 255), (0, 0, 0, 0))
gh.putalpha(gh.getchannel("A").point(lambda v: int(v * 0.07)))
wall.alpha_composite(gh, (1920 // 2 - 230, 1080 // 2 - 260))
wall.convert("RGB").save(A + "/usr/share/backgrounds/phantom.png")

ic = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
ImageDraw.Draw(ic).rounded_rectangle([8, 8, 248, 248], radius=56, fill=(124, 108, 240, 255))
ic.alpha_composite(ghost(176, (255, 255, 255, 255), (124, 108, 240, 255)), (40, 40))
ic.resize((64, 64), Image.LANCZOS).save(A + "/usr/share/pixmaps/phantom-start.png")
PY

# ---------- 6. Login, live user, services ----------
mkdir -p $A/etc/lightdm/lightdm.conf.d $A/etc/sudoers.d $A/etc/systemd/system/multi-user.target.wants $A/usr/local/bin

cat > $A/etc/lightdm/lightdm.conf.d/50-phantom.conf <<'EOF'
[Seat:*]
autologin-user=phantom
autologin-session=xfce
user-session=xfce
greeter-session=lightdm-gtk-greeter
EOF

echo '%wheel ALL=(ALL:ALL) NOPASSWD: ALL' > $A/etc/sudoers.d/10-phantom

cat > $A/etc/systemd/system/phantom-setup.service <<'EOF'
[Unit]
Description=Create the Phantom live user
Before=display-manager.service
After=local-fs.target

[Service]
Type=oneshot
ExecStart=/bin/sh -c 'id phantom >/dev/null 2>&1 || { groupadd -f autologin; useradd -m -G wheel,autologin,audio,video,storage -s /bin/bash phantom; passwd -d phantom; }'

[Install]
WantedBy=multi-user.target
EOF

cat > $A/etc/systemd/zram-generator.conf <<'EOF'
[zram0]
zram-size = ram / 2
compression-algorithm = zstd
EOF

ln -sf /etc/systemd/system/phantom-setup.service $A/etc/systemd/system/multi-user.target.wants/phantom-setup.service
ln -sf /usr/lib/systemd/system/NetworkManager.service $A/etc/systemd/system/multi-user.target.wants/NetworkManager.service
ln -sf /usr/lib/systemd/system/earlyoom.service $A/etc/systemd/system/multi-user.target.wants/earlyoom.service
ln -sf /usr/lib/systemd/system/lightdm.service $A/etc/systemd/system/display-manager.service
ln -sf /usr/lib/systemd/system/graphical.target $A/etc/systemd/system/default.target

# ---------- 7. Desktop look (copied into the live user's home) ----------
mkdir -p $XF/xfconf/xfce-perchannel-xml $XF/panel/launcher-3 $XF/panel/launcher-4 $XF/panel/launcher-5 $SKEL/.config/autostart $SKEL/Desktop

cat > $XF/xfconf/xfce-perchannel-xml/xsettings.xml <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xsettings" version="1.0">
  <property name="Net" type="empty">
    <property name="ThemeName" type="string" value="Arc-Dark"/>
    <property name="IconThemeName" type="string" value="Papirus-Dark"/>
  </property>
  <property name="Gtk" type="empty">
    <property name="FontName" type="string" value="Noto Sans 10"/>
  </property>
</channel>
EOF

cat > $XF/xfconf/xfce-perchannel-xml/xfwm4.xml <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfwm4" version="1.0">
  <property name="general" type="empty">
    <property name="theme" type="string" value="Arc-Dark"/>
    <property name="button_layout" type="string" value="|HMC"/>
    <property name="title_alignment" type="string" value="left"/>
    <property name="use_compositing" type="bool" value="true"/>
  </property>
</channel>
EOF

cat > $XF/xfconf/xfce-perchannel-xml/xfce4-panel.xml <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfce4-panel" version="1.0">
  <property name="configver" type="int" value="2"/>
  <property name="panels" type="array">
    <value type="int" value="1"/>
    <property name="panel-1" type="empty">
      <property name="position" type="string" value="p=8;x=0;y=0"/>
      <property name="length" type="uint" value="100"/>
      <property name="position-locked" type="bool" value="true"/>
      <property name="size" type="uint" value="46"/>
      <property name="background-style" type="uint" value="1"/>
      <property name="background-rgba" type="array">
        <value type="double" value="0.10"/>
        <value type="double" value="0.10"/>
        <value type="double" value="0.14"/>
        <value type="double" value="0.88"/>
      </property>
      <property name="plugin-ids" type="array">
        <value type="int" value="1"/>
        <value type="int" value="2"/>
        <value type="int" value="3"/>
        <value type="int" value="4"/>
        <value type="int" value="5"/>
        <value type="int" value="6"/>
        <value type="int" value="7"/>
        <value type="int" value="8"/>
        <value type="int" value="9"/>
        <value type="int" value="10"/>
      </property>
    </property>
  </property>
  <property name="plugins" type="empty">
    <property name="plugin-1" type="string" value="separator">
      <property name="expand" type="bool" value="true"/>
      <property name="style" type="uint" value="0"/>
    </property>
    <property name="plugin-2" type="string" value="whiskermenu"/>
    <property name="plugin-3" type="string" value="launcher">
      <property name="items" type="array"><value type="string" value="16000000001.desktop"/></property>
    </property>
    <property name="plugin-4" type="string" value="launcher">
      <property name="items" type="array"><value type="string" value="16000000002.desktop"/></property>
    </property>
    <property name="plugin-5" type="string" value="launcher">
      <property name="items" type="array"><value type="string" value="16000000003.desktop"/></property>
    </property>
    <property name="plugin-6" type="string" value="tasklist">
      <property name="show-labels" type="bool" value="false"/>
      <property name="grouping" type="uint" value="1"/>
    </property>
    <property name="plugin-7" type="string" value="separator">
      <property name="expand" type="bool" value="true"/>
      <property name="style" type="uint" value="0"/>
    </property>
    <property name="plugin-8" type="string" value="systray"/>
    <property name="plugin-9" type="string" value="pulseaudio"/>
    <property name="plugin-10" type="string" value="clock">
      <property name="mode" type="uint" value="2"/>
      <property name="digital-format" type="string" value="%I:%M %p%n%d/%m/%Y"/>
    </property>
  </property>
</channel>
EOF

cat > $XF/panel/whiskermenu-2.rc <<'EOF'
[General]
button-icon=/usr/share/pixmaps/phantom-start.png
button-title=Start
show-button-title=false
show-button-icon=true
menu-width=520
menu-height=560
EOF

cat > $XF/panel/launcher-3/16000000001.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=Files
Exec=thunar %U
Icon=system-file-manager
EOF
cat > $XF/panel/launcher-4/16000000002.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=Terminal
Exec=xfce4-terminal
Icon=utilities-terminal
EOF
cat > $XF/panel/launcher-5/16000000003.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=Browser
Exec=firefox %u
Icon=firefox
EOF

cat > $A/usr/local/bin/phantom-wallpaper <<'EOF'
#!/bin/sh
for i in 1 2 3 4 5 6; do
  sleep 2
  xfconf-query -c xfce4-desktop -l 2>/dev/null | grep last-image | while read -r p; do
    xfconf-query -c xfce4-desktop -p "$p" -s /usr/share/backgrounds/phantom.png
  done
done
EOF

cat > $SKEL/.config/autostart/phantom-wallpaper.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=Phantom wallpaper
Exec=sh /usr/local/bin/phantom-wallpaper
EOF

cat > $SKEL/.config/autostart/nm-applet.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=Network
Exec=nm-applet
EOF

cat > $SKEL/Desktop/install-phantom.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=Install Phantom OS
Exec=xfce4-terminal -e "sudo archinstall"
Icon=system-software-install
Terminal=false
EOF
chmod +x $SKEL/Desktop/install-phantom.desktop

echo "Phantom profile ready."
