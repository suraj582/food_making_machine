#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
app_dir="$repo_root/food_machine_app"
bundle_dir="$app_dir/build/linux/x64/release/bundle"
version="$(sed -n 's/^version:[[:space:]]*//p' "$app_dir/pubspec.yaml" | head -n 1 | cut -d+ -f1)"
architecture="$(uname -m)"
dist_dir="${FOOD_MACHINE_DIST_DIR:-$repo_root/dist}"
archive="$dist_dir/food-machine-linux-$architecture-$version.tar.gz"

if [[ -z "$version" ]]; then
  printf 'Could not read the app version from pubspec.yaml.\n' >&2
  exit 1
fi
if [[ ! -x "$bundle_dir/food_machine_app" ]]; then
  printf 'Linux release bundle missing; build it with flutter build linux --release first.\n' >&2
  exit 1
fi
command -v tar >/dev/null || { printf 'tar is required.\n' >&2; exit 1; }

mkdir -p "$dist_dir"
stage_dir="$(mktemp -d "${TMPDIR:-/tmp}/food-machine-package.XXXXXX")"
cleanup() {
  case "$stage_dir" in
    "${TMPDIR:-/tmp}"/food-machine-package.*) rm -rf -- "$stage_dir" ;;
    *) printf 'Refusing to remove unexpected staging path: %s\n' "$stage_dir" >&2; return 1 ;;
  esac
}
trap cleanup EXIT

package_dir="$stage_dir/food-machine-linux-$architecture-$version"
mkdir -p "$package_dir"
cp -a "$bundle_dir" "$package_dir/food_machine_app"
cat >"$package_dir/run-food-machine.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$script_dir/food_machine_app/food_machine_app" "$@"
EOF
chmod 755 "$package_dir/run-food-machine.sh"
cat >"$package_dir/INSTALL.txt" <<EOF
Food Machine Linux Flutter client $version ($architecture)

Run ./run-food-machine.sh from this directory after extraction.
The client defaults to http://127.0.0.1:8080/api/v1. Build with
--dart-define=FOOD_MACHINE_API=... when a different approved API URL is needed.

Requires a compatible Linux system with GTK and a working Secret Service
provider for saved sign-in and theme preferences. This archive contains only
the Flutter client; deploy the C backend, PostgreSQL and MQTT broker separately.
Machine commands remain disabled until protocol and safety approval.
EOF

tar -C "$stage_dir" -czf "$archive" "$(basename "$package_dir")"
printf 'Created %s\n' "$archive"
