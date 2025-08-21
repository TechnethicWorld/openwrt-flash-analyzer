#!/bin/sh
# OpenWrt Flash Summary Table (Advanced + YouTube Banner)
# Enhanced: usage bars, zero-block partitions, colored summary, and YouTube banner

have() { command -v "$1" >/dev/null 2>&1; }
print_hr() { printf '%s\n' "------------------------------------------------------------"; }

check_tools() {
    # Check if required tools are installed, otherwise try installing them
    tools="ubinfo awk grep cat"
    for t in $tools; do
        if ! have $t; then
            echo "⚠️ Tool '$t' not found."
            if have opkg; then
                echo "Attempting to install '$t'..."
                opkg update >/dev/null 2>&1
                opkg install $t -y >/dev/null 2>&1
            else
                echo "⚠️ Cannot install '$t'. Please install it manually."
            fi
        fi
    done
}

flash_type() {
    # Detect the flash type (NAND / NOR / Unknown)
    types=""
    for f in /sys/class/mtd/mtd*/type; do
        [ -f "$f" ] && types="$types $(cat "$f")"
    done
    echo "$types" | grep -qi "nand" && echo "NAND" && return
    echo "$types" | grep -Eqi "nor|spi-nor" && echo "NOR" && return
    echo "Unknown"
}

get_bad_blocks() {
    # Get the number of bad blocks for a given MTD partition
    d="/sys/class/mtd/mtd$1"
    [ -f "$d/bad_blocks" ] && cat "$d/bad_blocks" && return
    echo 0
}

get_total_blocks() {
    # Calculate total erase blocks from partition size and erase size
    d="/sys/class/mtd/mtd$1"
    [ -f "$d/size" ] && [ -f "$d/erasesize" ] || { echo 0; return; }
    size=$(cat "$d/size")
    erase=$(cat "$d/erasesize")
    echo $((size / erase))
}

get_reserved_blocks() {
    # Get reserved blocks for UBI partitions if available
    idx="$1"
    part_name=$(awk -F: -v id="$idx" 'NR>1 { if ($1=="mtd"id) {gsub(/"/,"",$2); n=split($2,a," "); print a[n]; exit}}' /proc/mtd)
    if [ "$part_name" = "ubi" ] && have ubinfo; then
        reserved=$(ubinfo -a 2>/dev/null | awk '/Count of reserved physical eraseblocks/ {print $6}')
        [ -n "$reserved" ] && echo "$reserved" && return
    fi
    echo 0
}

partition_description() {
    # Provide a human-readable description for known partition names
    case "$1" in
        booter) echo "Bootloader" ;;
        kernel) echo "Linux Kernel" ;;
        ubi) echo "Root filesystem (UBI/UBIFS)" ;;
        partitions) echo "MTD partition table" ;;
        routerboot) echo "Router boot config" ;;
        hard_config) echo "Hardware configuration" ;;
        bios) echo "BIOS settings" ;;
        soft_config) echo "Software config" ;;
        *) echo "Unknown" ;;
    esac
}

print_usage_bar() {
    # Draw a visual usage bar showing used vs free space
    used=$1
    total=$2
    width=20
    if [ "$total" -eq 0 ]; then
        printf "[N/A]"
    else
        used_bar=$(( (used * width) / 100 ))
        free_bar=$(( width - used_bar ))
        printf "[\033[41m%0.s \033[0m\033[42m%0.s\033[0m]" $(seq 1 $used_bar) $(seq 1 $free_bar)
    fi
}

print_youtube_banner() {
    # Display a YouTube channel banner at the end of the script
    echo
    echo -e "\033[1;36m══════════════════════════════════════════════════════════════\033[0m"
    echo -e "\033[1;36m│\033[0m   📢 \033[1;33mFollow our YouTube Channel for more tutorials!\033[0m        \033[1;36m│\033[0m"
    echo -e "\033[1;36m│\033[0m   📺 \033[1;37mChannel:\033[0m \033[1;32mTechnethic World – Routers & OpenWRT (Cyber Tech)\033[0m   \033[1;36m│\033[0m"
    echo -e "\033[1;36m│\033[0m   🔗 \033[1;37mLink:\033[0m \033[1;34mhttps://www.youtube.com/@TechNetLabOfficial\033[0m         \033[1;36m│\033[0m"
    echo -e "\033[1;36m══════════════════════════════════════════════════════════════\033[0m"
    echo
}

main() {
    # Main execution flow
    check_tools
    print_hr
    echo " OpenWrt Flash Summary (Advanced)"
    print_hr
    echo "Flash Type: $(flash_type)"
    print_hr

    # Table headers
    printf "%-6s %-15s %-10s %-10s %-10s %-10s %-8s %-25s\n" \
        "MTD" "Partition" "Total" "Bad" "Reserved" "Free" "Used%" "Description"
    print_hr

    # Display MTD partitions with details
    awk -F: 'NR>1 {gsub(/"/,"",$2); n=split($2,a," "); print $1,a[n]}' /proc/mtd | while read mtdname partname; do
        echo "$mtdname" | grep -q "ro" && continue
        idx=$(echo "$mtdname" | sed 's/mtd//')
        total=$(get_total_blocks "$idx")
        bad=$(get_bad_blocks "$idx")
        reserved=$(get_reserved_blocks "$idx")
        free=$((total - bad - reserved))
        [ "$total" -gt 0 ] && used_percent=$(( ((total - free)*100)/total )) || used_percent=0
        desc=$(partition_description "$partname")
        printf "%-6s %-15s %-10s %-10s %-10s %-10s %-8s %-25s " \
            "$mtdname" "$partname" "$total" "$bad" "$reserved" "$free" "$used_percent%" "$desc"
        print_usage_bar "$used_percent" "$total"
        printf "\n"
    done

    print_hr
    cat <<'TXT'
Legend:
  • Total    = Total eraseblocks in partition
  • Bad      = Factory + runtime bad blocks
  • Reserved = Blocks reserved by UBI (if any)
  • Free     = Usable blocks (Total - Bad - Reserved)
  • Used%    = Percentage of blocks used
  • Bar      = Red = used, Green = free
Notes:
  • NOR usually has no reserved blocks.
  • NAND often uses UBI for wear leveling and reserves some PEBs.
  • Use "ubinfo -a" for more details if available.
TXT
    print_hr

    # User-friendly summary
    echo "Simple Summary for Users:"
    awk -F: 'NR>1 {gsub(/"/,"",$2); n=split($2,a," "); print $1,a[n]}' /proc/mtd | while read mtdname partname; do
        echo "$mtdname" | grep -q "ro" && continue
        idx=$(echo "$mtdname" | sed 's/mtd//')
        total=$(get_total_blocks "$idx")
        bad=$(get_bad_blocks "$idx")
        reserved=$(get_reserved_blocks "$idx")
        free=$((total - bad - reserved))
        [ "$total" -gt 0 ] && used_percent=$(( ((total - free)*100)/total )) || used_percent=0
        desc=$(partition_description "$partname")
        if [ "$total" -eq 0 ]; then
            status="⚠️ Not applicable"
            color="\033[33m"
        elif [ "$free" -le 0 ]; then
            status="⚠️ Not enough usable blocks"
            color="\033[31m"
        else
            status="✅ OK"
            color="\033[32m"
        fi
        printf "${color}Partition '%s' (%s): %s free blocks, %s%% used, %s\033[0m\n" \
            "$partname" "$desc" "$free" "$used_percent" "$status"
    done
    print_hr

    # Show YouTube banner at the end
    print_youtube_banner
}

main "$@"
