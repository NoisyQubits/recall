#!/usr/bin/env zsh
set -euo pipefail

root=${0:A:h:h}
source "$root/recall.plugin.zsh"
version=$ZPREDICT_VERSION
outdir=${1:-$root/dist}
stage=$(mktemp -d "${TMPDIR:-/tmp}/recall-package.XXXXXX")
trap 'rm -rf "$stage"' EXIT

package_name="recall-${version}"
package_root="$stage/$package_name"
archive="$outdir/${package_name}.tar.gz"

mkdir -p "$outdir" "$package_root/bin" "$package_root/tests"
cp "$root/README.md" "$root/CHANGELOG.md" "$root/LICENSE" \
  "$root/recall.plugin.zsh" "$root/zpredict.plugin.zsh" \
  "$root/zpredict_coding_agent_spec.md" "$package_root/"
cp -R "$root/lib" "$package_root/"
cp "$root/bin/recall" "$root/bin/zpredict" "$package_root/bin/"

for test_file in run test_history test_ranking test_inline test_regressions test_views manual_inline_check bench_hotpath; do
  cp "$root/tests/${test_file}.zsh" "$package_root/tests/"
done
cp -R "$root/tests/fixtures" "$package_root/tests/"

tar -czf "$archive" -C "$stage" "$package_name"
if (( $+commands[shasum] )); then
  shasum -a 256 "$archive" > "$archive.sha256"
else
  sha256sum "$archive" > "$archive.sha256"
fi

print "Created: $archive"
print "Checksum: $archive.sha256"
