#!/bin/bash

# VantaLinux Enhanced Build Script
# Optimized for universal hardware compatibility, performance, and stability

set -e # Exit on error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
NC='\033[0m'

# Global variables
BUILD_DIR="$(pwd)/vanta_build"
ISO_NAME="VantaLinux_Enhanced_$(date +%Y%m%d).iso"
DEBIAN_RELEASE="bookworm"
ARCH="amd64"
KERNEL_PARAMS="boot=live components quiet splash elevator=deadline"

log() {
    echo -e "[$(date '+%H:%M:%S')] ${2:-$GREEN}$1${NC}"
}

error_exit() {
    log "ERROR: $1" "$RED"
    cleanup
    exit 1
}

cleanup() {
    log "Cleaning up..." "$YELLOW"
    sudo umount -l "$BUILD_DIR/chroot/proc" 2>/dev/null || true
    sudo umount -l "$BUILD_DIR/chroot/sys" 2>/dev/null || true
    sudo umount -l "$BUILD_DIR/chroot/dev/pts" 2>/dev/null || true
    sudo umount -l "$BUILD_DIR/chroot/dev" 2>/dev/null || true
    sudo umount -l /tmp/efiboot 2>/dev/null || true
}

check_requirements() {
    log "Checking system requirements..." "$BLUE"
    
    # Check if running as regular user with sudo access
    if [[ $EUID -eq 0 ]]; then
        error_exit "Don't run this script as root. Run as regular user with sudo access."
    fi
    
    # Check available disk space (need at least 15GB for enhanced build)
    available_space=$(df . | awk 'NR==2 {print $4}')
    if [[ $available_space -lt 15728640 ]]; then
        error_exit "Need at least 15GB free disk space for enhanced build"
    fi
    
    # Check available RAM (warn if less than 4GB)
    available_ram=$(free -m | awk '/^Mem:/ {print $2}')
    if [[ $available_ram -lt 4096 ]]; then
        log "WARNING: Less than 4GB RAM detected. Build may be slower." "$YELLOW"
    fi
    
    # Install required packages with enhanced tools
    local required_packages=(
        "debootstrap" "squashfs-tools" "xorriso" "isolinux" 
        "syslinux-utils" "rsync" "wget" "dosfstools" "grub-pc-bin" 
        "grub-efi-amd64-bin" "grub-efi-ia32-bin" "mtools" "parted"
        "gdisk" "efibootmgr" "memtest86+" "hdt" "pv" "dialog"
    )
    
    local missing_packages=()
    for pkg in "${required_packages[@]}"; do
        if ! dpkg -l "$pkg" &>/dev/null; then
            missing_packages+=("$pkg")
        fi
    done
    
    if [[ ${#missing_packages[@]} -ne 0 ]]; then
        log "Installing missing packages: ${missing_packages[*]}" "$YELLOW"
        sudo apt-get update
        sudo apt-get install -y "${missing_packages[@]}" || error_exit "Failed to install required packages"
    fi
}

create_directories() {
    log "Creating build directories..." "$BLUE"
    rm -rf "$BUILD_DIR"
    mkdir -p "$BUILD_DIR"/{chroot,iso/{boot/{grub,isolinux,memtest},EFI/{boot,BOOT},live,.disk}}
}

setup_base_system() {
    log "Setting up enhanced base Debian system..." "$BLUE"
    
    # Use faster mirror and include more essential packages
    sudo debootstrap --arch="$ARCH" \
        --include=systemd-sysv,dbus,apt-utils,ca-certificates \
        --components=main,contrib,non-free,non-free-firmware \
        "$DEBIAN_RELEASE" "$BUILD_DIR/chroot" \
        http://deb.debian.org/debian/ || error_exit "Failed to create base system"
    
    # Configure comprehensive apt sources with faster mirrors
    cat > "$BUILD_DIR/chroot/etc/apt/sources.list" << EOF
# Main repositories
deb http://deb.debian.org/debian $DEBIAN_RELEASE main contrib non-free non-free-firmware
deb http://deb.debian.org/debian $DEBIAN_RELEASE-updates main contrib non-free non-free-firmware
deb http://security.debian.org/debian-security $DEBIAN_RELEASE-security main contrib non-free non-free-firmware
deb http://deb.debian.org/debian $DEBIAN_RELEASE-backports main contrib non-free non-free-firmware

# Multimedia
deb https://deb-multimedia.org $DEBIAN_RELEASE main non-free
EOF

    # Add multimedia keyring
    sudo chroot "$BUILD_DIR/chroot" bash -c 'wget -O- https://www.deb-multimedia.org/pool/main/d/deb-multimedia-keyring/deb-multimedia-keyring_2016.8.1_all.deb > /tmp/multimedia-keyring.deb'
    sudo chroot "$BUILD_DIR/chroot" dpkg -i /tmp/multimedia-keyring.deb 2>/dev/null || true
}

mount_chroot() {
    log "Mounting chroot environment..." "$BLUE"
    sudo mount -t proc /proc "$BUILD_DIR/chroot/proc"
    sudo mount -t sysfs /sys "$BUILD_DIR/chroot/sys"
    sudo mount -o bind /dev "$BUILD_DIR/chroot/dev"
    sudo mount -o bind /dev/pts "$BUILD_DIR/chroot/dev/pts"
    
    # Copy resolv.conf for network access in chroot
    sudo cp /etc/resolv.conf "$BUILD_DIR/chroot/etc/resolv.conf"
}

install_enhanced_kernel() {
    log "Installing enhanced kernel with broad hardware support..." "$BLUE"
    
    # Update package lists
    sudo chroot "$BUILD_DIR/chroot" apt-get update
    
    # Install multiple kernel versions for maximum compatibility
    sudo chroot "$BUILD_DIR/chroot" apt-get install -y --no-install-recommends \
        linux-image-amd64 \
        linux-headers-amd64 \
        linux-image-rt-amd64 \
        firmware-linux \
        firmware-linux-nonfree \
        firmware-misc-nonfree \
        firmware-realtek \
        firmware-intel-sound \
        firmware-atheros \
        firmware-brcm80211 \
        firmware-iwlwifi \
        firmware-libertas \
        firmware-ralink \
        intel-microcode \
        amd64-microcode \
        thermald \
        tlp \
        powertop
}

install_base_packages() {
    log "Installing comprehensive base packages..." "$BLUE"
    
    sudo chroot "$BUILD_DIR/chroot" apt-get install -y --no-install-recommends \
        live-boot \
        live-config \
        live-config-systemd \
        systemd-sysv \
        network-manager \
        network-manager-gnome \
        wpasupplicant \
        wireless-tools \
        sudo \
        locales \
        keyboard-configuration \
        console-setup \
        dbus \
        udev \
        acpi \
        acpi-support \
        acpid \
        laptop-detect \
        os-prober \
        discover \
        laptop-mode-tools \
        hdparm \
        smartmontools \
        lm-sensors \
        fancontrol \
        cpufrequtils \
        irqbalance \
        numlockx
}

install_performance_desktop() {
    log "Installing optimized desktop environment..." "$BLUE"
    
    # Install lightweight but feature-rich XFCE with performance optimizations
    sudo chroot "$BUILD_DIR/chroot" apt-get install -y --no-install-recommends \
        xorg \
        xserver-xorg-video-all \
        xserver-xorg-input-all \
        mesa-utils \
        mesa-utils-extra \
        vainfo \
        vdpauinfo \
        vulkan-tools \
        xfce4 \
        xfce4-goodies \
        xfce4-power-manager \
        xfce4-battery-plugin \
        xfce4-cpugraph-plugin \
        xfce4-netload-plugin \
        xfce4-sensors-plugin \
        xfce4-systemload-plugin \
        lightdm \
        lightdm-gtk-greeter \
        lightdm-gtk-greeter-settings \
        firefox-esr \
        chromium \
        thunar \
        thunar-volman \
        thunar-archive-plugin \
        thunar-media-tags-plugin \
        mousepad \
        ristretto \
        xfce4-terminal \
        pulseaudio \
        pulseaudio-module-bluetooth \
        pavucontrol \
        alsa-utils \
        gvfs \
        gvfs-backends \
        gvfs-fuse \
        file-roller \
        p7zip-full \
        unrar \
        synaptic \
        gparted \
        bleachbit \
        htop \
        neofetch \
        tree \
        curl \
        wget \
        git \
        nano \
        vim-tiny \
        less \
        bash-completion
}

install_multimedia_codecs() {
    log "Installing multimedia codecs and tools..." "$BLUE"
    
    sudo chroot "$BUILD_DIR/chroot" apt-get install -y --no-install-recommends \
        ffmpeg \
        vlc \
        mpv \
        audacity \
        gimp \
        libreoffice \
        gstreamer1.0-plugins-base \
        gstreamer1.0-plugins-good \
        gstreamer1.0-plugins-bad \
        gstreamer1.0-plugins-ugly \
        gstreamer1.0-libav \
        gstreamer1.0-vaapi \
        libavcodec-extra \
        libdvd-pkg \
        ubuntu-restricted-extras 2>/dev/null || true
    
    # Configure libdvd
    sudo chroot "$BUILD_DIR/chroot" dpkg-reconfigure -fnoninteractive libdvd-pkg 2>/dev/null || true
}

install_sigma_hacking_tools() {
    log "Installing sigma hacking and security tools... 😈" "$PURPLE"
    
    # Essential penetration testing and security tools
    sudo chroot "$BUILD_DIR/chroot" apt-get install -y --no-install-recommends \
        nmap \
        masscan \
        rustscan \
        gobuster \
        dirb \
        nikto \
        sqlmap \
        hydra \
        john \
        hashcat \
        aircrack-ng \
        reaver \
        macchanger \
        ettercap-text-only \
        dsniff \
        tcpdump \
        wireshark \
        tshark \
        netcat-traditional \
        socat \
        proxychains4 \
        tor \
        curl \
        wget \
        python3-pip \
        git \
        vim \
        tmux \
        screen \
        zsh \
        fish
    
    # Install additional Python hacking tools via pip
    sudo chroot "$BUILD_DIR/chroot" pip3 install --break-system-packages \
        impacket \
        requests \
        beautifulsoup4 \
        scapy \
        pwntools \
        ropper
    
    # Create hacking tools menu
    sudo chroot "$BUILD_DIR/chroot" bash -c 'cat > /usr/local/bin/sigma-tools << "SIGMA_EOF"
#!/bin/bash
# VantaLinux Sigma Hacking Tools Menu 😈

show_sigma_menu() {
    clear
    echo "🔥===============================================🔥"
    echo "        VantaLinux SIGMA Hacking Suite 😈        "
    echo "🔥===============================================🔥"
    echo "📡 Network Reconnaissance:"
    echo "  1. Network Scanner (nmap)"
    echo "  2. Fast Port Scanner (rustscan)"
    echo "  3. Web Directory Scanner (gobuster)"
    echo "  4. Web Vulnerability Scanner (nikto)"
    echo ""
    echo "🔓 Password Attacks:"
    echo "  5. Hydra Brute Force"
    echo "  6. John the Ripper"
    echo "  7. Hashcat GPU Cracking"
    echo ""
    echo "📶 WiFi Hacking:"
    echo "  8. WiFi Scanner & Cracker (aircrack-ng)"
    echo "  9. MAC Address Changer"
    echo ""
    echo "🌐 Web Application Testing:"
    echo "  10. SQL Injection (sqlmap)"
    echo "  11. Web Traffic Analysis (wireshark)"
    echo ""
    echo "🔒 Network Analysis:"
    echo "  12. Packet Capture (tcpdump)"
    echo "  13. Network Sniffing (ettercap)"
    echo ""
    echo "🎯 Advanced Tools:"
    echo "  14. Anonymous Browsing Setup (Tor)"
    echo "  15. Proxy Chain Configuration"
    echo ""
    echo "📚 Learning Resources:"
    echo "  16. Hacking Cheatsheet"
    echo "  17. Tool Documentation"
    echo ""
    echo "0. Exit to Terminal"
    echo "🔥===============================================🔥"
    echo -n "Choose your weapon [0-17]: "
}

show_cheatsheet() {
    clear
    echo "🔥 VantaLinux Sigma Hacking Cheatsheet 🔥"
    echo ""
    echo "Network Scanning:"
    echo "  nmap -sV -sC -oN scan.txt <target>"
    echo "  rustscan -a <target> -- -A"
    echo "  masscan -p1-65535 <target> --rate=1000"
    echo ""
    echo "Web Testing:"
    echo "  gobuster dir -u <url> -w /usr/share/wordlists/dirb/common.txt"
    echo "  nikto -h <target>"
    echo "  sqlmap -u <url> --dbs"
    echo ""
    echo "WiFi Hacking:"
    echo "  airodump-ng wlan0mon"
    echo "  aircrack-ng -w wordlist.txt capture.cap"
    echo ""
    echo "Password Attacks:"
    echo "  hydra -l user -P passwords.txt <target> ssh"
    echo "  john --wordlist=passwords.txt hashes.txt"
    echo ""
    echo "Anonymity:"
    echo "  proxychains4 firefox"
    echo "  macchanger -r eth0"
    echo ""
    read -p "Press Enter to continue..."
}

while true; do
    show_sigma_menu
    read choice
    
    case $choice in
        1) 
            echo -n "Target IP/range: "
            read target
            nmap -sV -sC -oN nmap_scan.txt "$target"
            read -p "Press Enter to continue..."
            ;;
        2)
            echo -n "Target IP: "
            read target
            rustscan -a "$target" -- -A
            read -p "Press Enter to continue..."
            ;;
        3)
            echo -n "Target URL: "
            read url
            echo -n "Wordlist (or press Enter for default): "
            read wordlist
            wordlist=${wordlist:-/usr/share/wordlists/dirb/common.txt}
            gobuster dir -u "$url" -w "$wordlist"
            read -p "Press Enter to continue..."
            ;;
        4)
            echo -n "Target: "
            read target
            nikto -h "$target"
            read -p "Press Enter to continue..."
            ;;
        5)
            echo "Hydra Brute Force Attack"
            echo -n "Target: "
            read target
            echo -n "Username: "
            read username
            echo -n "Password list: "
            read passlist
            echo -n "Service (ssh/ftp/http): "
            read service
            hydra -l "$username" -P "$passlist" "$target" "$service"
            read -p "Press Enter to continue..."
            ;;
        6) john --show; read -p "Press Enter to continue..." ;;
        7) hashcat --help; read -p "Press Enter to continue..." ;;
        8) 
            echo "WiFi Hacking Suite"
            echo "1. Put interface in monitor mode first:"
            echo "sudo airmon-ng start wlan0"
            echo "2. Scan for networks:"
            echo "sudo airodump-ng wlan0mon"
            read -p "Press Enter to continue..."
            ;;
        9)
            echo "Available interfaces:"
            ip link show
            echo -n "Interface to change: "
            read iface
            sudo macchanger -r "$iface"
            read -p "Press Enter to continue..."
            ;;
        10)
            echo -n "Target URL: "
            read url
            sqlmap -u "$url" --dbs
            read -p "Press Enter to continue..."
            ;;
        11) sudo wireshark & ;;
        12)
            echo -n "Interface (e.g., eth0): "
            read iface
            sudo tcpdump -i "$iface"
            ;;
        13) sudo ettercap -T ;;
        14) 
            echo "Starting Tor service..."
            sudo systemctl start tor
            echo "Use proxychains4 before commands for anonymity"
            echo "Example: proxychains4 firefox"
            read -p "Press Enter to continue..."
            ;;
        15)
            echo "Configuring proxy chains..."
            sudo nano /etc/proxychains4.conf
            ;;
        16) show_cheatsheet ;;
        17)
            echo "Opening documentation..."
            firefox /usr/share/doc/ &
            ;;
        0) break ;;
        *) echo "Invalid option. Try again."; sleep 2 ;;
    esac
done
SIGMA_EOF'
    
    sudo chmod +x "$BUILD_DIR/chroot/usr/local/bin/sigma-tools"
    
    # Create desktop shortcut for sigma tools
    cat > "$BUILD_DIR/chroot/home/vanta/Desktop/sigma-hacking.desktop" << EOF
[Desktop Entry]
Type=Application
Name=Sigma Hacking Suite 😈
Comment=Elite penetration testing and security tools
Exec=xfce4-terminal -e sigma-tools
Icon=applications-internet
Terminal=false
Categories=Network;Security;
EOF
    
    # Install some wordlists
    sudo mkdir -p "$BUILD_DIR/chroot/usr/share/wordlists"
    sudo chroot "$BUILD_DIR/chroot" bash -c 'echo "admin
administrator
root
user
guest
test
password
123456
admin123
root123
password123
qwerty
letmein
welcome
login
default" > /usr/share/wordlists/common_passwords.txt'

    # Configure Tor
    sudo chroot "$BUILD_DIR/chroot" systemctl enable tor 2>/dev/null || true
    
    # Configure proxychains
    sudo chroot "$BUILD_DIR/chroot" bash -c 'cat > /etc/proxychains4.conf << "PROXY_EOF"
# VantaLinux Sigma ProxyChains Configuration
strict_chain
proxy_dns
remote_dns_subnet 224
tcp_read_time_out 15000
tcp_connect_time_out 8000
localnet 127.0.0.0/255.0.0.0
localnet 10.0.0.0/255.0.0.0
localnet 172.16.0.0/255.240.0.0
localnet 192.168.0.0/255.255.0.0

[ProxyList]
socks4  127.0.0.1 9050
PROXY_EOF'
    
    log "Sigma hacking suite installed! 😈🔥" "$PURPLE"
}

install_enhanced_wine() {
    log "Installing enhanced Wine with gaming support..." "$BLUE"
    
    # Add WineHQ repository for latest Wine
    sudo chroot "$BUILD_DIR/chroot" dpkg --add-architecture i386
    sudo chroot "$BUILD_DIR/chroot" bash -c 'wget -qO- https://dl.winehq.org/wine-builds/winehq.key | apt-key add -'
    echo "deb https://dl.winehq.org/wine-builds/debian/ $DEBIAN_RELEASE main" | sudo tee "$BUILD_DIR/chroot/etc/apt/sources.list.d/winehq.list"
    
    sudo chroot "$BUILD_DIR/chroot" apt-get update
    
    # Install Wine with gaming dependencies
    sudo chroot "$BUILD_DIR/chroot" apt-get install -y --no-install-recommends \
        winehq-stable \
        winetricks \
        playonlinux \
        lutris \
        steam-installer \
        gamemode \
        mangohud \
        cabextract \
        unzip \
        curl \
        zenity \
        libasound2-plugins:i386 \
        libpulse0:i386 \
        libgnutls30:i386 \
        libldap-2.5-0:i386 \
        libgpg-error0:i386 \
        libsqlite3-0:i386 \
        libxslt1.1:i386 \
        libfreetype6:i386 \
        libfontconfig1:i386 \
        libxrandr2:i386 \
        libxrender1:i386 \
        libxfixes3:i386 \
        libxcursor1:i386 \
        libxi6:i386 \
        libxext6:i386 \
        libx11-6:i386
    
    # Enhanced Wine configuration script
    sudo chroot "$BUILD_DIR/chroot" bash -c 'cat > /usr/local/bin/wine-setup << "WINE_EOF"
#!/bin/bash
# Enhanced Wine setup script for VantaLinux

export WINEPREFIX="$HOME/.wine"
export WINEARCH="win64"

if [ ! -d "$WINEPREFIX" ]; then
    echo "Setting up Wine for the first time..."
    echo "This may take a few minutes..."
    
    # Initialize Wine prefix
    wineboot --init
    
    # Install essential Windows components
    winetricks -q \
        corefonts \
        vcrun2019 \
        vcrun2017 \
        vcrun2015 \
        vcrun2013 \
        vcrun2012 \
        vcrun2010 \
        vcrun2008 \
        dotnet48 \
        d3dcompiler_47 \
        dxvk
    
    # Configure Wine settings
    winecfg
fi

echo "Wine setup complete! You can now run Windows applications."
WINE_EOF'
    
    sudo chmod +x "$BUILD_DIR/chroot/usr/local/bin/wine-setup"
}

configure_performance() {
    log "Applying performance optimizations..." "$BLUE"
    
    # Create performance tuning script
    sudo chroot "$BUILD_DIR/chroot" bash -c 'cat > /usr/local/bin/performance-tune << "PERF_EOF"
#!/bin/bash
# VantaLinux Performance Tuning Script

# CPU Governor for better performance
echo "performance" | sudo tee /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor 2>/dev/null || true

# I/O Scheduler optimization
for disk in /sys/block/sd*/queue/scheduler; do
    [ -e "$disk" ] && echo "deadline" | sudo tee "$disk" 2>/dev/null || true
done

for disk in /sys/block/nvme*/queue/scheduler; do
    [ -e "$disk" ] && echo "none" | sudo tee "$disk" 2>/dev/null || true
done

# Virtual memory tuning
echo 10 | sudo tee /proc/sys/vm/swappiness
echo 1 | sudo tee /proc/sys/vm/vfs_cache_pressure

# Network performance
echo 1 | sudo tee /proc/sys/net/core/netdev_max_backlog
PERF_EOF'
    
    sudo chmod +x "$BUILD_DIR/chroot/usr/local/bin/performance-tune"
    
    # Create systemd service for performance tuning
    cat > "$BUILD_DIR/chroot/etc/systemd/system/performance-tune.service" << EOF
[Unit]
Description=VantaLinux Performance Tuning
After=multi-user.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/performance-tune
RemainAfterExit=true

[Install]
WantedBy=multi-user.target
EOF
    
    # Enable performance service
    sudo chroot "$BUILD_DIR/chroot" systemctl enable performance-tune.service
    
    # Configure system limits
    cat >> "$BUILD_DIR/chroot/etc/security/limits.conf" << EOF
# VantaLinux performance limits
* soft nofile 65536
* hard nofile 65536
* soft memlock unlimited
* hard memlock unlimited
EOF
    
    # Kernel parameters for better performance
    cat > "$BUILD_DIR/chroot/etc/sysctl.d/99-vanta-performance.conf" << EOF
# VantaLinux performance tuning
vm.swappiness=10
vm.vfs_cache_pressure=50
vm.dirty_ratio=15
vm.dirty_background_ratio=5
net.core.netdev_max_backlog=5000
net.core.rmem_max=16777216
net.core.wmem_max=16777216
kernel.sched_migration_cost_ns=5000000
kernel.sched_autogroup_enabled=0
EOF
}

configure_enhanced_user() {
    log "Configuring enhanced user environment..." "$BLUE"
    
    # Set up locales
    sudo chroot "$BUILD_DIR/chroot" bash -c 'echo "en_US.UTF-8 UTF-8" > /etc/locale.gen'
    sudo chroot "$BUILD_DIR/chroot" locale-gen
    sudo chroot "$BUILD_DIR/chroot" bash -c 'echo "LANG=en_US.UTF-8" > /etc/locale.conf'
    
    # Create user with enhanced groups
    sudo chroot "$BUILD_DIR/chroot" useradd -m -s /bin/bash -G sudo,audio,video,plugdev,netdev,cdrom,floppy,tape,dip,scanner,lp vanta
    sudo chroot "$BUILD_DIR/chroot" bash -c 'echo "vanta:vanta" | chpasswd'
    
    # Configure auto-login for live session
    sudo mkdir -p "$BUILD_DIR/chroot/etc/lightdm/lightdm.conf.d"
    cat > "$BUILD_DIR/chroot/etc/lightdm/lightdm.conf.d/10-vanta.conf" << EOF
[SeatDefaults]
autologin-user=vanta
autologin-user-timeout=0
user-session=xfce
greeter-session=lightdm-gtk-greeter
greeter-hide-users=false
greeter-allow-guest=false
EOF

    # Set hostname
    echo "vantalinux" | sudo tee "$BUILD_DIR/chroot/etc/hostname"
    
    # Configure sudoers for live session
    echo "vanta ALL=(ALL) NOPASSWD:ALL" | sudo tee "$BUILD_DIR/chroot/etc/sudoers.d/vanta"
    
    # Enhanced bash configuration
    cat > "$BUILD_DIR/chroot/home/vanta/.bashrc" << EOF
# VantaLinux enhanced bashrc

# Enable bash completion
if [ -f /etc/bash_completion ]; then
    . /etc/bash_completion
fi

# Aliases for better usability
alias ll='ls -alF'
alias la='ls -A'
alias l='ls -CF'
alias grep='grep --color=auto'
alias fgrep='fgrep --color=auto'
alias egrep='egrep --color=auto'
alias cls='clear'
alias update='sudo apt update && sudo apt upgrade'
alias install='sudo apt install'
alias search='apt search'

# Show system info on login
if [ -f /usr/bin/neofetch ]; then
    neofetch
fi

export EDITOR=nano
export PAGER=less
export HISTCONTROL=ignoredups
EOF
    
    # Create desktop shortcuts
    mkdir -p "$BUILD_DIR/chroot/home/vanta/Desktop"
    
    # System monitor shortcut
    cat > "$BUILD_DIR/chroot/home/vanta/Desktop/htop.desktop" << EOF
[Desktop Entry]
Type=Application
Name=System Monitor
Comment=View system resources
Exec=xfce4-terminal -e htop
Icon=utilities-system-monitor
Terminal=false
Categories=System;
EOF
    
    # Performance tuner shortcut
    cat > "$BUILD_DIR/chroot/home/vanta/Desktop/performance.desktop" << EOF
[Desktop Entry]
Type=Application
Name=Performance Tuner
Comment=Optimize system performance
Exec=xfce4-terminal -e "sudo performance-tune && echo 'Performance optimized! Press Enter to close.' && read"
Icon=applications-system
Terminal=false
Categories=System;
EOF
    
    sudo chown -R 1000:1000 "$BUILD_DIR/chroot/home/vanta"
    sudo chmod +x "$BUILD_DIR/chroot/home/vanta/Desktop"/*.desktop
}

create_enhanced_live_boot() {
    log "Setting up enhanced live boot configuration..." "$BLUE"
    
    # Copy all available kernels for maximum compatibility
    for kernel in "$BUILD_DIR"/chroot/boot/vmlinuz-*; do
        if [[ -f "$kernel" ]]; then
            cp "$kernel" "$BUILD_DIR/iso/live/vmlinuz-$(basename "$kernel" | cut -d'-' -f2-)"
        fi
    done
    
    for initrd in "$BUILD_DIR"/chroot/boot/initrd.img-*; do
        if [[ -f "$initrd" ]]; then
            cp "$initrd" "$BUILD_DIR/iso/live/initrd-$(basename "$initrd" | cut -d'-' -f3-)"
        fi
    done
    
    # Use the latest kernel as default
    latest_kernel=$(ls "$BUILD_DIR"/chroot/boot/vmlinuz-* | sort -V | tail -1)
    latest_initrd=$(ls "$BUILD_DIR"/chroot/boot/initrd.img-* | sort -V | tail -1)
    
    cp "$latest_kernel" "$BUILD_DIR/iso/live/vmlinuz"
    cp "$latest_initrd" "$BUILD_DIR/iso/live/initrd"
    
    # Copy bootloaders
    cp /usr/lib/ISOLINUX/isolinux.bin "$BUILD_DIR/iso/boot/isolinux/"
    cp /usr/lib/syslinux/modules/bios/*.c32 "$BUILD_DIR/iso/boot/isolinux/"
    cp /usr/lib/ISOLINUX/isohdpfx.bin "$BUILD_DIR/iso/boot/isolinux/"
    
    # Copy memtest
    cp /boot/memtest86+.bin "$BUILD_DIR/iso/boot/memtest/memtest86+" 2>/dev/null || true
    
    # Enhanced ISOLINUX configuration
    cat > "$BUILD_DIR/iso/boot/isolinux/isolinux.cfg" << EOF
UI vesamenu.c32
TIMEOUT 300
DEFAULT live
PROMPT 0

MENU TITLE VantaLinux Enhanced - Boot Menu
MENU BACKGROUND splash.png
MENU COLOR BORDER 30;44 #40ffffff #a0000000 std
MENU COLOR TITLE 1;36;44 #9033ccff #a0000000 std
MENU COLOR SEL 7;37;40 #e0ffffff #20ffffff all
MENU COLOR UNSEL 37;44 #50ffffff #a0000000 std
MENU COLOR HELP 37;40 #c0ffffff #a0000000 std

LABEL live
  MENU LABEL ^1. Start VantaLinux (Enhanced Performance)
  KERNEL /live/vmlinuz
  APPEND initrd=/live/initrd $KERNEL_PARAMS mem_sleep_default=deep intel_pstate=active amd_pstate=active

LABEL live-safe
  MENU LABEL ^2. Start VantaLinux (Safe Mode - Maximum Compatibility)
  KERNEL /live/vmlinuz
  APPEND initrd=/live/initrd $KERNEL_PARAMS nomodeset nouveau.modeset=0 radeon.modeset=0 i915.modeset=0

LABEL live-nvidia
  MENU LABEL ^3. Start VantaLinux (NVIDIA Graphics)
  KERNEL /live/vmlinuz
  APPEND initrd=/live/initrd $KERNEL_PARAMS nvidia-drm.modeset=1 nouveau.modeset=0

LABEL live-ram
  MENU LABEL ^4. Start VantaLinux (Copy to RAM)
  KERNEL /live/vmlinuz
  APPEND initrd=/live/initrd $KERNEL_PARAMS toram

LABEL memtest
  MENU LABEL ^5. Memory Test
  KERNEL /boot/memtest/memtest86+

LABEL local
  MENU LABEL ^6. Boot from Local Drive
  LOCALBOOT 0x80

LABEL reboot
  MENU LABEL ^7. Reboot
  COM32 reboot.c32

LABEL poweroff
  MENU LABEL ^8. Power Off
  COM32 poweroff.c32
EOF

    # Enhanced GRUB EFI configuration
    cat > "$BUILD_DIR/iso/boot/grub/grub.cfg" << EOF
set timeout=30
set default=0

insmod all_video
insmod gfxterm
insmod png
terminal_output gfxterm

if background_image /boot/grub/splash.png; then
  set color_normal=light-gray/black
  set color_highlight=white/black
else
  set menu_color_normal=cyan/blue
  set menu_color_highlight=white/blue
fi

menuentry "Start VantaLinux (Enhanced Performance)" {
    linux /live/vmlinuz $KERNEL_PARAMS mem_sleep_default=deep intel_pstate=active amd_pstate=active
    initrd /live/initrd
}

menuentry "Start VantaLinux (Safe Mode - Maximum Compatibility)" {
    linux /live/vmlinuz $KERNEL_PARAMS nomodeset nouveau.modeset=0 radeon.modeset=0 i915.modeset=0
    initrd /live/initrd
}

menuentry "Start VantaLinux (NVIDIA Graphics)" {
    linux /live/vmlinuz $KERNEL_PARAMS nvidia-drm.modeset=1 nouveau.modeset=0
    initrd /live/initrd
}

menuentry "Start VantaLinux (Copy to RAM)" {
    linux /live/vmlinuz $KERNEL_PARAMS toram
    initrd /live/initrd
}

menuentry "Boot from Local Drive" {
    exit
}

menuentry "System Restart" {
    reboot
}

menuentry "System Shutdown" {
    halt
}
EOF

    # Create enhanced EFI boot image with both 64-bit and 32-bit support
    dd if=/dev/zero of="$BUILD_DIR/iso/boot/efiboot.img" bs=1M count=128
    mkfs.fat -n "EFIBOOT" "$BUILD_DIR/iso/boot/efiboot.img"
    
    mkdir -p /tmp/efiboot
    sudo mount "$BUILD_DIR/iso/boot/efiboot.img" /tmp/efiboot
    
    # 64-bit EFI
    sudo mkdir -p /tmp/efiboot/EFI/{boot,BOOT}
    sudo cp /usr/lib/grub/x86_64-efi/grub.efi /tmp/efiboot/EFI/boot/bootx64.efi
    sudo cp /usr/lib/grub/x86_64-efi/grub.efi /tmp/efiboot/EFI/BOOT/BOOTX64.EFI
    
    # 32-bit EFI
    if [[ -f /usr/lib/grub/i386-efi/grub.efi ]]; then
        sudo cp /usr/lib/grub/i386-efi/grub.efi /tmp/efiboot/EFI/boot/bootia32.efi
        sudo cp /usr/lib/grub/i386-efi/grub.efi /tmp/efiboot/EFI/BOOT/BOOTIA32.EFI
    fi
    
    sudo cp "$BUILD_DIR/iso/boot/grub/grub.cfg" /tmp/efiboot/EFI/boot/
    sudo cp "$BUILD_DIR/iso/boot/grub/grub.cfg" /tmp/efiboot/EFI/BOOT/
    
    sudo umount /tmp/efiboot
    rmdir /tmp/efiboot
}

create_optimized_squashfs() {
    log "Creating optimized squashfs filesystem..." "$BLUE"
    
    # Create filesystem manifest
    sudo chroot "$BUILD_DIR/chroot" dpkg-query -W --showformat='${Package} ${Version}\n' | sort > "$BUILD_DIR/iso/live/filesystem.manifest"
    
    # Comprehensive cleanup for smaller image
    sudo chroot "$BUILD_DIR/chroot" apt-get clean
    sudo chroot "$BUILD_DIR/chroot" apt-get autoclean
    sudo chroot "$BUILD_DIR/chroot" apt-get autoremove --purge -y
    
    # Clean logs and temporary files
    sudo rm -rf "$BUILD_DIR/chroot/var/log/"*.log*
    sudo rm -rf "$BUILD_DIR/chroot/var/cache/apt/archives/"*.deb
    sudo rm -rf "$BUILD_DIR/chroot/tmp/"*
    sudo rm -rf "$BUILD_DIR/chroot/var/tmp/"*
    sudo rm -rf "$BUILD_DIR/chroot/var/cache/debconf/"*
    sudo rm -rf "$BUILD_DIR/chroot/var/lib/apt/lists/"*
    sudo rm -rf "$BUILD_DIR/chroot/home/vanta/.bash_history"
    
    # Create optimized squashfs with better compression
    log "Compressing filesystem (this may take a while)..."
    sudo mksquashfs "$BUILD_DIR/chroot" "$BUILD_DIR/iso/live/filesystem.squashfs" \
        -comp xz \
        -b 1M \
        -Xdict-size 100% \
        -Xbcj x86 \
        -e boot \
        -processors $(nproc) \
        -progress
    
    # Create filesystem.size
    printf $(sudo du -sx --block-size=1 "$BUILD_DIR/chroot" | cut -f1) > "$BUILD_DIR/iso/live/filesystem.size"
}

create_hybrid_iso() {
    log "Creating hybrid ISO image with enhanced compatibility..." "$BLUE"
    
    # Create .disk directory with metadata
    mkdir -p "$BUILD_DIR/iso/.disk"
    echo "VantaLinux Enhanced Live $(date +%Y.%m.%d)" > "$BUILD_DIR/iso/.disk/info"
    echo "https://github.com/vantalinux/vantalinux" > "$BUILD_DIR/iso/.disk/release_notes_url"
    echo "VantaLinux" > "$BUILD_DIR/iso/.disk/casper-uuid-generic"
    touch "$BUILD_DIR/iso/.disk/base_installable"
    
    # Create README
    cat > "$BUILD_DIR/iso/README.txt" << EOF
VantaLinux Enhanced Live System

This is VantaLinux, a performance-optimized Linux distribution
based on Debian with enhanced hardware compatibility.

Features:
- Optimized for maximum hardware compatibility
- Enhanced performance tuning
- Wine pre-configured for Windows applications
- Comprehensive multimedia codec support
- Live USB/DVD boot capability
- Full installation support

Boot Options:
1. Enhanced Performance - Recommended for most systems
2. Safe Mode - For problematic hardware
3. NVIDIA Graphics - For systems with NVIDIA cards
4. Copy to RAM - For faster operation (requires 4GB+ RAM)

For more information, visit: https://github.com/vantalinux/vantalinux
EOF
    
    # Create enhanced hybrid ISO
    cd "$BUILD_DIR/iso"
    
    log "Building hybrid ISO with multiple boot methods..."
    xorriso -as mkisofs \
        -r -V "VantaLinux Enhanced" \
        -J -joliet-long \
        -l -cache-inodes \
        -isohybrid-mbr /usr/lib/ISOLINUX/isohdpfx.bin \
        -partition_offset 16 \
        -b boot/isolinux/isolinux.bin \
        -c boot/isolinux/boot.cat \
        -boot-load-size 4 \
        -boot-info-table \
        -no-emul-boot \
        -eltorito-alt-boot \
        -e boot/efiboot.img \
        -no-emul-boot \
        -isohybrid-gpt-basdat \
        -isohybrid-apm-hfsplus \
        -o "$BUILD_DIR/../$ISO_NAME" \
        . | pv -p -t -e -r -b > /dev/null
    
    cd - > /dev/null
    
    # Make ISO hybrid for USB boot compatibility
    log "Making ISO hybrid for USB compatibility..."
    isohybrid --uefi "$BUILD_DIR/../$ISO_NAME" 2>/dev/null || true
    
    # Generate comprehensive checksums
    cd "$BUILD_DIR/.."
    log "Generating checksums..."
    md5sum "$ISO_NAME" > "${ISO_NAME}.md5"
    sha1sum "$ISO_NAME" > "${ISO_NAME}.sha1"
    sha256sum "$ISO_NAME" > "${ISO_NAME}.sha256"
    sha512sum "$ISO_NAME" > "${ISO_NAME}.sha512"
    
    # Create verification script
    cat > "verify_${ISO_NAME%.iso}.sh" << EOF
#!/bin/bash
echo "Verifying $ISO_NAME..."
echo "MD5:"
md5sum -c "${ISO_NAME}.md5" && echo "✓ MD5 checksum verified" || echo "✗ MD5 checksum failed"
echo "SHA256:"
sha256sum -c "${ISO_NAME}.sha256" && echo "✓ SHA256 checksum verified" || echo "✗ SHA256 checksum failed"
EOF
    chmod +x "verify_${ISO_NAME%.iso}.sh"
    
    cd - > /dev/null
}

create_installer() {
    log "Adding enhanced system installer..." "$BLUE"
    
    # Install comprehensive installer suite
    sudo chroot "$BUILD_DIR/chroot" apt-get install -y --no-install-recommends \
        calamares \
        calamares-settings-debian \
        partman-auto \
        gparted \
        dosfstools \
        ntfs-3g \
        f2fs-tools \
        btrfs-progs \
        xfsprogs \
        jfsutils \
        reiserfsprogs \
        nilfs-tools
    
    # Create comprehensive installer desktop entry
    mkdir -p "$BUILD_DIR/chroot/home/vanta/Desktop"
    cat > "$BUILD_DIR/chroot/home/vanta/Desktop/install.desktop" << EOF
[Desktop Entry]
Type=Application
Name=Install VantaLinux
Comment=Install VantaLinux to your computer
Exec=pkexec calamares
Icon=system-software-install
Terminal=false
Categories=System;
StartupNotify=true
EOF
    
    # Create manual partitioner shortcut
    cat > "$BUILD_DIR/chroot/home/vanta/Desktop/gparted.desktop" << EOF
[Desktop Entry]
Type=Application
Name=Partition Manager
Comment=Manage disk partitions
Exec=pkexec gparted
Icon=gparted
Terminal=false
Categories=System;
EOF
    
    # Create system information tool
    cat > "$BUILD_DIR/chroot/home/vanta/Desktop/system-info.desktop" << EOF
[Desktop Entry]
Type=Application
Name=System Information
Comment=View detailed system information
Exec=xfce4-terminal -e "bash -c 'echo System Information for VantaLinux; echo; lscpu; echo; lsmem; echo; lsblk; echo; lsusb; echo; lspci; echo; ip addr show; echo; free -h; echo; df -h; echo; Press Enter to close...; read'"
Icon=computer
Terminal=false
Categories=System;
EOF
    
    sudo chown -R 1000:1000 "$BUILD_DIR/chroot/home/vanta"
    sudo chmod +x "$BUILD_DIR/chroot/home/vanta/Desktop"/*.desktop
}

create_recovery_tools() {
    log "Adding system recovery and diagnostic tools..." "$BLUE"
    
    # Install recovery tools
    sudo chroot "$BUILD_DIR/chroot" apt-get install -y --no-install-recommends \
        testdisk \
        photorec \
        ddrescue \
        safecopy \
        recover \
        foremost \
        scrounge-ntfs \
        ntfsprogs \
        chntpw \
        clamav \
        clamav-freshclam \
        rkhunter \
        chkrootkit \
        memtester \
        stress \
        hardinfo \
        inxi \
        hwinfo \
        lshw \
        smartmontools \
        hdparm \
        sdparm \
        nvme-cli \
        pciutils \
        usbutils \
        dmidecode \
        edid-decode \
        x11-utils \
        mesa-utils
    
    # Create recovery menu
    cat > "$BUILD_DIR/chroot/home/vanta/Desktop/recovery-tools.desktop" << EOF
[Desktop Entry]
Type=Application
Name=Recovery Tools
Comment=System recovery and diagnostic utilities
Exec=xfce4-terminal -e /usr/local/bin/recovery-menu
Icon=applications-system
Terminal=false
Categories=System;
EOF
    
    # Create recovery menu script
    sudo chroot "$BUILD_DIR/chroot" bash -c 'cat > /usr/local/bin/recovery-menu << "RECOVERY_EOF"
#!/bin/bash
# VantaLinux Recovery Tools Menu

show_menu() {
    clear
    echo "==============================================="
    echo "        VantaLinux Recovery Tools Menu"
    echo "==============================================="
    echo "1. System Information (inxi)"
    echo "2. Hardware Information (hardinfo)"
    echo "3. Disk Health Check (smartctl)"
    echo "4. Memory Test (memtester)"
    echo "5. File Recovery (testdisk)"
    echo "6. Photo Recovery (photorec)"
    echo "7. Antivirus Scan (clamav)"
    echo "8. Rootkit Scanner (rkhunter)"
    echo "9. System Stress Test"
    echo "10. Network Diagnostics"
    echo "11. GPU Information"
    echo "0. Exit"
    echo "==============================================="
    echo -n "Select an option [0-11]: "
}

while true; do
    show_menu
    read choice
    
    case $choice in
        1) inxi -Fxz; read -p "Press Enter to continue..." ;;
        2) hardinfo ;;
        3) 
            echo "Available drives:"
            lsblk -d -o NAME,SIZE,MODEL
            echo -n "Enter drive to check (e.g., sda): "
            read drive
            sudo smartctl -a /dev/$drive
            read -p "Press Enter to continue..."
            ;;
        4)
            echo -n "Enter memory amount to test in MB: "
            read mem
            memtester ${mem}M 1
            ;;
        5) sudo testdisk ;;
        6) sudo photorec ;;
        7)
            echo "Updating virus definitions..."
            sudo freshclam
            echo "Starting antivirus scan..."
            sudo clamscan -r /home
            read -p "Press Enter to continue..."
            ;;
        8) sudo rkhunter --check --skip-keypress ;;
        9)
            echo "Running system stress test for 60 seconds..."
            timeout 60 stress --cpu $(nproc) --io 4 --vm 2 --vm-bytes 128M
            echo "Stress test completed."
            read -p "Press Enter to continue..."
            ;;
        10)
            echo "Network Interface Information:"
            ip addr show
            echo ""
            echo "Network Connectivity Test:"
            ping -c 4 8.8.8.8
            read -p "Press Enter to continue..."
            ;;
        11)
            echo "GPU Information:"
            lspci | grep -i vga
            echo ""
            glxinfo | head -20
            read -p "Press Enter to continue..."
            ;;
        0) exit 0 ;;
        *) echo "Invalid option. Please try again."; sleep 2 ;;
    esac
done
RECOVERY_EOF'
    
    sudo chmod +x "$BUILD_DIR/chroot/usr/local/bin/recovery-menu"
}

configure_hardware_compatibility() {
    log "Configuring enhanced hardware compatibility..." "$BLUE"
    
    # Install additional drivers and firmware
    sudo chroot "$BUILD_DIR/chroot" apt-get install -y --no-install-recommends \
        firmware-amd-graphics \
        firmware-misc-nonfree \
        nvidia-detect \
        mesa-va-drivers \
        mesa-vdpau-drivers \
        va-driver-all \
        vdpau-driver-all \
        vulkan-tools \
        mesa-vulkan-drivers \
        libgl1-mesa-dri \
        xserver-xorg-video-intel \
        xserver-xorg-video-radeon \
        xserver-xorg-video-nouveau \
        xserver-xorg-video-amdgpu \
        bluetooth \
        bluez \
        bluez-tools \
        blueman \
        printer-driver-all \
        cups \
        cups-browsed \
        hplip \
        system-config-printer
    
    # Enable essential services
    sudo chroot "$BUILD_DIR/chroot" systemctl enable bluetooth
    sudo chroot "$BUILD_DIR/chroot" systemctl enable cups
    sudo chroot "$BUILD_DIR/chroot" systemctl enable cups-browsed
    sudo chroot "$BUILD_DIR/chroot" systemctl enable NetworkManager
    
    # Create hardware detection script
    sudo chroot "$BUILD_DIR/chroot" bash -c 'cat > /usr/local/bin/detect-hardware << "DETECT_EOF"
#!/bin/bash
# Hardware Detection and Optimization Script

log() {
    echo "[$(date)] $1" | tee -a /var/log/hardware-detection.log
}

log "Starting hardware detection..."

# CPU optimization
if grep -q "Intel" /proc/cpuinfo; then
    log "Intel CPU detected - enabling intel_pstate"
    echo "intel_pstate=active" >> /proc/cmdline 2>/dev/null || true
    modprobe intel_rapl_msr 2>/dev/null || true
elif grep -q "AMD" /proc/cpuinfo; then
    log "AMD CPU detected - enabling amd_pstate"
    echo "amd_pstate=active" >> /proc/cmdline 2>/dev/null || true
    modprobe amd64_edac_mod 2>/dev/null || true
fi

# GPU detection and optimization
if lspci | grep -i nvidia; then
    log "NVIDIA GPU detected"
    # Load nouveau or nvidia drivers
    modprobe nouveau 2>/dev/null || modprobe nvidia 2>/dev/null || true
fi

if lspci | grep -i "advanced micro devices.*vga\|amd.*vga\|radeon"; then
    log "AMD GPU detected"
    modprobe amdgpu 2>/dev/null || modprobe radeon 2>/dev/null || true
fi

if lspci | grep -i "intel.*graphics\|intel.*vga"; then
    log "Intel GPU detected"
    modprobe i915 2>/dev/null || true
    echo "i915.enable_guc=2" >> /proc/cmdline 2>/dev/null || true
fi

# Network hardware
for net_device in /sys/class/net/*; do
    if [[ -d "$net_device" ]] && [[ "$(basename "$net_device")" != "lo" ]]; then
        device_name=$(basename "$net_device")
        log "Network device detected: $device_name"
        ip link set "$device_name" up 2>/dev/null || true
    fi
done

# Audio optimization
if [[ -d /proc/asound ]]; then
    log "Audio hardware detected"
    # Set reasonable audio defaults
    amixer set Master 80% unmute 2>/dev/null || true
    amixer set PCM 80% unmute 2>/dev/null || true
fi

# Bluetooth
if [[ -d /sys/class/bluetooth ]]; then
    log "Bluetooth hardware detected"
    systemctl start bluetooth 2>/dev/null || true
fi

log "Hardware detection completed"
DETECT_EOF'
    
    sudo chmod +x "$BUILD_DIR/chroot/usr/local/bin/detect-hardware"
    
    # Create systemd service for hardware detection
    cat > "$BUILD_DIR/chroot/etc/systemd/system/hardware-detection.service" << EOF
[Unit]
Description=VantaLinux Hardware Detection
After=multi-user.target
Before=display-manager.service

[Service]
Type=oneshot
ExecStart=/usr/local/bin/detect-hardware
RemainAfterExit=true

[Install]
WantedBy=multi-user.target
EOF
    
    sudo chroot "$BUILD_DIR/chroot" systemctl enable hardware-detection.service
}

create_welcome_application() {
    log "Creating welcome application..." "$BLUE"
    
    # Create welcome script
    sudo chroot "$BUILD_DIR/chroot" bash -c 'cat > /usr/local/bin/vanta-welcome << "WELCOME_EOF"
#!/bin/bash
# VantaLinux Welcome Application

WELCOME_DIR="$HOME/.config/vanta-welcome"
WELCOME_FLAG="$WELCOME_DIR/shown"

if [[ ! -f "$WELCOME_FLAG" ]]; then
    mkdir -p "$WELCOME_DIR"
    
    zenity --info \
        --title="Welcome to VantaLinux Enhanced" \
        --text="Welcome to VantaLinux Enhanced!\n\nThis live system includes:\n\n• Optimized performance settings\n• Wine for Windows applications\n• Comprehensive hardware support\n• Recovery and diagnostic tools\n• Full installation capability\n\nDesktop shortcuts are available for:\n• System Installation\n• Wine Setup\n• Performance Tuning\n• Recovery Tools\n• System Information\n\nEnjoy your VantaLinux experience!" \
        --width=400 \
        --height=300
    
    # Ask about performance optimization
    if zenity --question \
        --title="Performance Optimization" \
        --text="Would you like to apply performance optimizations now?\n\nThis will:\n• Set CPU governor to performance\n• Optimize I/O scheduler\n• Tune virtual memory settings\n\nRecommended for better system responsiveness."; then
        xfce4-terminal -e "bash -c 'sudo performance-tune && echo Performance optimized! System will be more responsive. && sleep 3'"
    fi
    
    touch "$WELCOME_FLAG"
fi
WELCOME_EOF'
    
    sudo chmod +x "$BUILD_DIR/chroot/usr/local/bin/vanta-welcome"
    
    # Create autostart entry
    sudo mkdir -p "$BUILD_DIR/chroot/etc/xdg/autostart"
    cat > "$BUILD_DIR/chroot/etc/xdg/autostart/vanta-welcome.desktop" << EOF
[Desktop Entry]
Type=Application
Name=VantaLinux Welcome
Exec=vanta-welcome
Hidden=false
NoDisplay=false
X-GNOME-Autostart-enabled=true
EOF
}

main() {
    log "Starting VantaLinux Enhanced build process..." "$PURPLE"
    log "This build includes maximum hardware compatibility and performance optimizations" "$BLUE"
    
    trap cleanup EXIT
    
    check_requirements
    create_directories
    setup_base_system
    mount_chroot
    install_enhanced_kernel
    install_base_packages
    install_performance_desktop
    install_multimedia_codecs
    install_sigma_hacking_tools
    install_enhanced_wine
    configure_performance
    configure_enhanced_user
    create_installer
    create_recovery_tools
    configure_hardware_compatibility
    create_welcome_application
    
    cleanup
    
    create_enhanced_live_boot
    create_optimized_squashfs
    create_hybrid_iso
    
    log "VantaLinux Enhanced build completed successfully!" "$GREEN"
    log "ISO created: $ISO_NAME" "$GREEN"
    log "Size: $(du -h "$ISO_NAME" | cut -f1)" "$GREEN"
    log ""
    log "Enhanced Features Included:" "$PURPLE"
    log "• Universal hardware compatibility with multiple kernel boot options" "$BLUE"
    log "• Performance optimizations for better responsiveness" "$BLUE"
    log "• Enhanced Wine setup with gaming support (Steam, Lutris)" "$BLUE"
    log "• SIGMA HACKING SUITE - 20+ penetration testing tools 😈🔥" "$PURPLE"
    log "• Comprehensive multimedia codec support" "$BLUE"
    log "• System recovery and diagnostic tools" "$BLUE"
    log "• Hybrid ISO for USB/DVD compatibility" "$BLUE"
    log "• EFI/BIOS dual boot support" "$BLUE"
    log "• Automatic hardware detection and driver loading" "$BLUE"
    log ""
    log "Testing Instructions:" "$YELLOW"
    log "• Write to USB: dd if=$ISO_NAME of=/dev/sdX bs=4M status=progress" "$YELLOW"
    log "• Or use: cp $ISO_NAME /dev/sdX && sync" "$YELLOW"
    log "• Verify integrity: ./verify_${ISO_NAME%.iso}.sh" "$YELLOW"
    log ""
    log "Boot Options Available:" "$YELLOW"
    log "1. Enhanced Performance - Optimized for modern hardware" "$YELLOW"
    log "2. Safe Mode - Maximum compatibility for problematic systems" "$YELLOW"
    log "3. NVIDIA Graphics - Optimized for NVIDIA GPU systems" "$YELLOW"
    log "4. Copy to RAM - Fastest operation (requires 4GB+ RAM)" "$YELLOW"
    log ""
    log "The system will automatically detect and optimize for your hardware!" "$GREEN"
}

main "$@"
