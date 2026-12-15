#!/bin/bash
#
# Build the LAMMPS container images defined in docker/Dockerfile from this
# repository checkout.
#
#   docker/build.sh serial            # one variant
#   docker/build.sh serial mpi        # several
#   docker/build.sh all               # serial, mpi, openmp and gpu
#
# Variants: serial mpi openmp gpu devel
#
# Images are tagged  ${LAMMPS_IMAGE:-lammps-fork}:<variant>.
# Settings are taken from environment variables (all optional):
#
#   LAMMPS_IMAGE        image name prefix                       (lammps-fork)
#   BASE_IMAGE          ubuntu:24.04, debian:12, debian:13 ...  (ubuntu:24.04)
#   LAMMPS_PACKAGES     e.g. "KSPACE MOLECULE RIGID"
#   WITH_KOKKOS_OPENMP  "no" leaves KOKKOS out of the openmp image
#   CUDA_VERSION        CUDA toolkit of the gpu image           (12.6.3)
#   GPU_PREC            double | mixed | single                 (double)
#   GPU_MULTIARCH       "no" builds only for GPU_ARCH (faster)  (yes)
#   GPU_ARCH            e.g. sm_89, used with GPU_MULTIARCH=no
#   BUILD_JOBS          parallel compile jobs                   (all cores)
#   EXTRA_CMAKE_ARGS    extra flags for cmake, e.g. "-D PKG_RIGID=yes"
#   PLATFORM            e.g. linux/amd64 (default: the host platform; the gpu
#                       image is forced to linux/amd64 on non-x86 hosts)
#   DOCKER_BUILD_ARGS   extra arguments for `docker build`, e.g. "--no-cache"

set -euo pipefail

usage() {
  sed -n '3,/^$/p' "$0" | sed 's/^# \{0,1\}//'
  exit "${1:-0}"
}

cd "$(dirname "$0")/.."          # the repository root is the build context

variants=()
for arg in "$@"; do
  case "$arg" in
    -h|--help) usage 0 ;;
    all)       variants+=(serial mpi openmp gpu) ;;
    serial|mpi|openmp|gpu|devel) variants+=("$arg") ;;
    *) echo "unknown variant: $arg" >&2; usage 2 ;;
  esac
done
[ "${#variants[@]}" -gt 0 ] || usage 2

image=${LAMMPS_IMAGE:-lammps-fork}
revision=$(git describe --always --dirty 2>/dev/null || echo unknown)

build_args=(--build-arg "GIT_REVISION=${revision}")
for name in BASE_IMAGE LAMMPS_PACKAGES WITH_KOKKOS_OPENMP CUDA_VERSION CUDA_UBUNTU \
            GPU_PREC GPU_MULTIARCH GPU_ARCH BUILD_JOBS EXTRA_CMAKE_ARGS; do
  if [ -n "${!name:-}" ]; then
    build_args+=(--build-arg "${name}=${!name}")
  fi
done

for variant in "${variants[@]}"; do
  platform=()
  if [ -n "${PLATFORM:-}" ]; then
    platform=(--platform "$PLATFORM")
  elif [ "$variant" = gpu ] && [ "$(uname -m)" != x86_64 ]; then
    echo "note: the gpu image is built for linux/amd64; on $(uname -m) this runs under emulation (slow)" >&2
    platform=(--platform linux/amd64)
  fi

  echo "=== building ${image}:${variant} (revision ${revision})"
  # shellcheck disable=SC2086  # DOCKER_BUILD_ARGS is meant to be word split
  docker build -f docker/Dockerfile --target "$variant" \
         ${platform[@]+"${platform[@]}"} "${build_args[@]}" ${DOCKER_BUILD_ARGS:-} \
         -t "${image}:${variant}" .
done

echo "=== done:"
docker images "${image}" --format '  {{.Repository}}:{{.Tag}}  {{.Size}}'
