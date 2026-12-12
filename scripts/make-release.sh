#!/usr/bin/env bash
set -euo pipefail

die() {
    printf '%s\n' "$1" >&2
    exit 1
}

if (( $# > 1 )); then
    die "Usage: $0 [output-directory]"
fi

repo_root=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
version=$(<"$repo_root/VERSION")
if [[ ! $version =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]]; then
    die "VERSION must contain a major.minor or major.minor.patch release number."
fi

tag="v$version"
if ! revision=$(git -C "$repo_root" rev-parse --verify --quiet "refs/tags/$tag^{commit}"); then
    die "Release tag $tag does not exist."
fi
if ! tagged_version=$(git -C "$repo_root" show "${revision}:VERSION") || [[ $tagged_version != "$version" ]]; then
    die "VERSION at tag $tag must be $version."
fi

output_dir=${1:-.}
mkdir -p -- "$output_dir"
output_dir=$(CDPATH= cd -- "$output_dir" && pwd)
release_dir="fyajl-$version"
archive_name="$release_dir.tar.gz"
archive="$output_dir/$archive_name"
if [[ -e $archive || -L $archive ]]; then
    die "Archive already exists: $archive"
fi

work_dir=$(mktemp -d "$output_dir/.fyajl-release.XXXXXX")
trap 'rm -rf -- "$work_dir"' EXIT
git -C "$repo_root" archive --format=tar --prefix="$release_dir/" "$revision" | tar -xf - -C "$work_dir"

source_file="$work_dir/$release_dir/src/fyajl_parser_type.F90"
version_line="    string = 'development'"
if [[ $(grep -Fxc -- "$version_line" "$source_file") != 1 ]]; then
    die "Expected one development version declaration in src/fyajl_parser_type.F90."
fi
sed "s/^$version_line$/    string = '$version'/" "$source_file" > "$work_dir/stamped.f90"
mv -- "$work_dir/stamped.f90" "$source_file"

cat > "$work_dir/check-version.f90" <<'FORTRAN'
program check_version
  use fyajl_parser_type, only: fyajl_get_version
  implicit none
  print '(a)', fyajl_get_version()
end program check_version
FORTRAN
(
    cd -- "$work_dir"
    "${FC:-gfortran}" "$source_file" check-version.f90 -o check-version
)
reported_version=$("$work_dir/check-version")
if [[ $reported_version != "$version" ]]; then
    die "Expected version $version from the standalone parser, got $reported_version."
fi

tar -czf "$work_dir/$archive_name" -C "$work_dir" "$release_dir"
mv -n -- "$work_dir/$archive_name" "$output_dir/"
if [[ -e $work_dir/$archive_name ]]; then
    die "Archive already exists: $archive"
fi
printf '%s\n' "$archive"
