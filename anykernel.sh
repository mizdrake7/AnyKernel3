### AnyKernel3 Ramdisk Mod Script
## osm0sis @ xda-developers

### AnyKernel setup
# global properties
properties() { '
kernel.string=AirStorm kernel for Redmi 13C/13R 5G and POCO M6 5G
do.devicecheck=1
do.modules=0
do.systemless=1
do.cleanup=1
do.cleanuponabort=0
device.name1=air
device.name2=atmos
device.name3=
device.name4=
device.name5=
supported.versions=
supported.patchlevels=
supported.vendorpatchlevels=
'; } # end properties


### AnyKernel install
## boot files attributes
boot_attributes() {
set_perm_recursive 0 0 755 644 $RAMDISK/*;
set_perm_recursive 0 0 750 750 $RAMDISK/init* $RAMDISK/sbin;
} # end attributes

# boot shell variables
BLOCK=boot;
IS_SLOT_DEVICE=1;
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=auto;

# import functions/variables and setup patching - see for reference (DO NOT REMOVE)
. tools/ak3-core.sh;

# boot install
split_boot;
flash_boot;
## end boot install


## vendor_boot files attributes
vendor_boot_attributes() {
set_perm_recursive 0 0 755 644 $RAMDISK/*;
set_perm_recursive 0 0 750 750 $RAMDISK/init* $RAMDISK/sbin;
} # end attributes

# vendor_boot shell variables
rm -f $AKHOME/Image* $AKHOME/zImage* $AKHOME/dtb* $AKHOME/kernel*;
BLOCK=vendor_boot;
IS_SLOT_DEVICE=1;
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=auto;
NO_MAGISK_CHECK=1;

# reset for vendor_boot patching
reset_ak;

# vendor_boot install
split_boot;

has_mod_files() {
  [ -d "$1" ] || return 1;
  [ -f "$1/modules.dep" ] && return 0;
  [ -f "$1/modules.load" ] && return 0;
  for _ko in "$1/"*.ko; do
    [ -f "$_ko" ] && return 0;
    break;
  done;
  return 1;
}

if [ -d "$SPLITIMG/vendor_ramdisk" ]; then
  mod_dir="";
  if [ -f "$SPLITIMG/vendor_ramdisk/ramdisk.cpio" ]; then
    unpack_vendorrd platform;
    has_mod_files "$VENDORRD/ramdisk/lib/modules" && mod_dir="$VENDORRD/ramdisk/lib/modules";
  fi;
  if [ ! "$mod_dir" ] && [ -f "$SPLITIMG/vendor_ramdisk/dlkm.cpio" ]; then
    unpack_vendorrd dlkm;
    has_mod_files "$VENDORRD/dlkm/lib/modules" && mod_dir="$VENDORRD/dlkm/lib/modules";
  fi;
  if [ ! "$mod_dir" ]; then
    unpack_ramdisk;
    for d in $VENDORRD/*; do
      if has_mod_files "$d/lib/modules"; then
        mod_dir="$d/lib/modules";
        break;
      fi;
    done;
  fi;
  [ "$mod_dir" ] || mod_dir="$VENDORRD/ramdisk/lib/modules";
else
  unpack_ramdisk;
  mod_dir="$RAMDISK/lib/modules";
fi;

if [ -d "$AKHOME/nh_modules/ko" ]; then
  ui_print " " "Installing AirStorm kernel & NetHunter modules...";
  mkdir -p "$mod_dir";
  chmod 755 "$mod_dir";
  chown 0:0 "$mod_dir";

  # Detect stock Xiaomi HyperOS/MIUI vendor_boot modules with proprietary ABI
  is_xiaomi_stock=0;
  if [ -f "$mod_dir/mi-memory.ko" ] || [ -f "$mod_dir/xm_smart_chg.ko" ] || [ -f "$mod_dir/miev.ko" ]; then
    is_xiaomi_stock=1;
    ui_print " " "Stock Xiaomi vendor_boot detected; preserving Xiaomi ABI modules...";
  fi;

  installed_list="$AKHOME/installed_kos.list";
  : > "$installed_list";
  replace_count=0;
  add_count=0;
  hold_count=0;

  for ko in "$AKHOME/nh_modules/ko/"*.ko; do
    [ -f "$ko" ] || continue;
    ko_name=$(basename "$ko");

    if [ "$is_xiaomi_stock" -eq 1 ] && [ -f "$AKHOME/nh_modules/xiaomi_hold.list" ]; then
      if grep -qxF "$ko_name" "$AKHOME/nh_modules/xiaomi_hold.list"; then
        [ -f "$mod_dir/$ko_name" ] && hold_count=$((hold_count + 1));
        continue;
      fi;
    fi;

    existed=0;
    [ -f "$mod_dir/$ko_name" ] && existed=1;

    if [ "$existed" -eq 1 ] || grep -qxF "$ko_name" "$AKHOME/nh_modules/modules.load"; then
      cp -f "$ko" "$mod_dir/$ko_name" || abort "Failed to stage $ko_name!";
      chmod 644 "$mod_dir/$ko_name";
      chown 0:0 "$mod_dir/$ko_name";
      echo "$ko_name" >> "$installed_list";
      if [ "$existed" -eq 1 ]; then
        replace_count=$((replace_count + 1));
      else
        add_count=$((add_count + 1));
      fi;
    fi;
  done;

  # Stage transitive dependencies of installed/replaced modules (still respecting xiaomi_hold.list)
  if [ -f "$AKHOME/nh_modules/modules.dep" ] && [ -s "$installed_list" ]; then
    extra_deps=$(awk '
      NR==FNR { want[$1]=1; next }
      {
        mod=$1; sub(/:.*/, "", mod); sub(/^@PREFIX@/, "", mod);
        if (mod in want) {
          for (i=2; i<=NF; i++) {
            d=$i; sub(/^@PREFIX@/, "", d);
            if (d != "" && !(d in want)) print d;
          }
        }
      }
    ' "$installed_list" "$AKHOME/nh_modules/modules.dep" | sort -u);
    for dep_name in $extra_deps; do
      [ -f "$AKHOME/nh_modules/ko/$dep_name" ] || continue;
      if [ "$is_xiaomi_stock" -eq 1 ] && [ -f "$AKHOME/nh_modules/xiaomi_hold.list" ]; then
        if grep -qxF "$dep_name" "$AKHOME/nh_modules/xiaomi_hold.list"; then
          continue;
        fi;
      fi;
      if [ ! -f "$mod_dir/$dep_name" ]; then
        cp -f "$AKHOME/nh_modules/ko/$dep_name" "$mod_dir/$dep_name" || abort "Failed to stage dep $dep_name!";
        chmod 644 "$mod_dir/$dep_name";
        chown 0:0 "$mod_dir/$dep_name";
        echo "$dep_name" >> "$installed_list";
        add_count=$((add_count + 1));
      fi;
    done;
  fi;

  # Merge modules.dep preserving existing prefix (e.g. /lib/modules/)
  touch "$mod_dir/modules.dep";
  first_dep=$(grep -m1 '\.ko:' "$mod_dir/modules.dep" 2>/dev/null | cut -d: -f1);
  case "$first_dep" in
    */*) dep_prefix="${first_dep%/*}/";;
    *) dep_prefix="";;
  esac;
  [ -s "$mod_dir/modules.dep" ] || dep_prefix="/lib/modules/";

  if [ -f "$AKHOME/nh_modules/modules.dep" ] && [ -s "$installed_list" ]; then
    awk '
      NR==FNR { rm[$1]=1; next }
      {
        t=$0; sub(/:.*/, "", t); sub(/.*\//, "", t);
        if (!(t in rm)) print $0;
      }
    ' "$installed_list" "$mod_dir/modules.dep" > "$mod_dir/modules.dep.tmp" \
      || abort "Failed to filter modules.dep!";
    awk '
      NR==FNR { want[$1]=1; next }
      {
        t=$0; sub(/:.*/, "", t); sub(/^@PREFIX@/, "", t);
        if (t in want) print $0;
      }
    ' "$installed_list" "$AKHOME/nh_modules/modules.dep" | sed "s;@PREFIX@;$dep_prefix;g" >> "$mod_dir/modules.dep.tmp" \
      || abort "Failed to append modules.dep!";
    mv -f "$mod_dir/modules.dep.tmp" "$mod_dir/modules.dep";
    chmod 644 "$mod_dir/modules.dep";
    chown 0:0 "$mod_dir/modules.dep";
  fi;

  # Merge modules.alias idempotently for installed/replaced modules
  if [ -f "$AKHOME/nh_modules/modules.alias" ] && [ -s "$installed_list" ]; then
    touch "$mod_dir/modules.alias";
    awk '
      NR==FNR {
        m=$1; sub(/\.ko$/, "", m); gsub(/-/, "_", m);
        rm[m]=1; next;
      }
      /^# BEGIN AIRSTORM/ { skip=1; next }
      /^# END AIRSTORM/ { skip=0; next }
      skip { next }
      {
        last=$NF; gsub(/-/, "_", last);
        if ($1 == "alias" && (last in rm)) next;
        print $0;
      }
    ' "$installed_list" "$mod_dir/modules.alias" > "$mod_dir/modules.alias.tmp" \
      || abort "Failed to filter modules.alias!";
    {
      echo "# BEGIN AIRSTORM ALIASES";
      awk '
        NR==FNR {
          m=$1; sub(/\.ko$/, "", m); gsub(/-/, "_", m);
          want[m]=1; next;
        }
        {
          last=$NF; gsub(/-/, "_", last);
          if ($1 == "alias" && (last in want)) print $0;
        }
      ' "$installed_list" "$AKHOME/nh_modules/modules.alias";
      echo "# END AIRSTORM ALIASES";
    } >> "$mod_dir/modules.alias.tmp" || abort "Failed to append modules.alias!";
    mv -f "$mod_dir/modules.alias.tmp" "$mod_dir/modules.alias";
    chmod 644 "$mod_dir/modules.alias";
    chown 0:0 "$mod_dir/modules.alias";
  fi;

  # Merge modules.softdep if present
  if [ -f "$AKHOME/nh_modules/modules.softdep" ] && [ -s "$installed_list" ]; then
    touch "$mod_dir/modules.softdep";
    awk '
      /^# BEGIN AIRSTORM/ { skip=1; next }
      /^# END AIRSTORM/ { skip=0; next }
      skip { next }
      { print $0 }
    ' "$mod_dir/modules.softdep" > "$mod_dir/modules.softdep.tmp" \
      || abort "Failed to filter modules.softdep!";
    {
      echo "# BEGIN AIRSTORM SOFTDEP";
      cat "$AKHOME/nh_modules/modules.softdep";
      echo "# END AIRSTORM SOFTDEP";
    } >> "$mod_dir/modules.softdep.tmp" || abort "Failed to append modules.softdep!";
    mv -f "$mod_dir/modules.softdep.tmp" "$mod_dir/modules.softdep";
    chmod 644 "$mod_dir/modules.softdep";
    chown 0:0 "$mod_dir/modules.softdep";
  fi;

  # Append auto-load modules (NetHunter + GPU OC + Thermal + ZRAM) in dependency order
  if [ -f "$AKHOME/nh_modules/modules.load" ]; then
    touch "$mod_dir/modules.load";
    first_load=$(grep -m1 '\.ko$' "$mod_dir/modules.load" 2>/dev/null || true);
    case "$first_load" in
      */*) load_prefix="${first_load%/*}/";;
      *) load_prefix="";;
    esac;
    while IFS= read -r mod || [ "$mod" ]; do
      [ "$mod" ] || continue;
      if [ -f "$mod_dir/$mod" ]; then
        sed 's;.*/;;' "$mod_dir/modules.load" | grep -qxF "$mod" || echo "${load_prefix}${mod}" >> "$mod_dir/modules.load";
      fi;
    done < "$AKHOME/nh_modules/modules.load";
    chmod 644 "$mod_dir/modules.load";
    chown 0:0 "$mod_dir/modules.load";
  fi;

  rm -f "$mod_dir"/modules.*.bin "$installed_list";
  ui_print " " "Modules updated: $replace_count replaced, $add_count added, $hold_count held.";
fi;

repack_ramdisk;
flash_boot;
## end vendor_boot install
