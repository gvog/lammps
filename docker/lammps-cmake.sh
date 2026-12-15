#!/bin/bash
#
# Configure, build and install LAMMPS inside the Docker image build.
# Called from docker/Dockerfile; every setting comes from an environment
# variable so that all image variants share this single piece of logic.
#
#   WITH_MPI        yes|no   build with MPI (default no)
#   WITH_OPENMP     yes|no   OpenMP threading + OPENMP package (default no)
#   WITH_KOKKOS     yes|no   KOKKOS package (OpenMP backend if WITH_OPENMP=yes,
#                            otherwise the serial backend) (default no)
#   WITH_GPU        yes|no   GPU package with the CUDA backend (default no)
#   LAMMPS_PACKAGES          space separated list of packages to enable
#   GPU_PREC        double|mixed|single                      (default double)
#   GPU_ARCH        e.g. sm_89; only used if GPU_MULTIARCH=no (default sm_89)
#   GPU_MULTIARCH   yes|no   build CUDA kernels for all architectures
#   BUILD_JOBS               parallel build jobs (default: number of cores)
#   EXTRA_CMAKE_ARGS         anything else for the cmake command line

set -euo pipefail

SRC=${SRC:-/src}
BUILD=${BUILD:-/tmp/lammps-build}
PREFIX=${PREFIX:-/opt/lammps}
WITH_MPI=${WITH_MPI:-no}
WITH_OPENMP=${WITH_OPENMP:-no}
WITH_KOKKOS=${WITH_KOKKOS:-no}
WITH_GPU=${WITH_GPU:-no}
LAMMPS_PACKAGES=${LAMMPS_PACKAGES:-KSPACE MOLECULE EXTRA-MOLECULE REACTION}
GPU_PREC=${GPU_PREC:-double}
GPU_ARCH=${GPU_ARCH:-sm_89}
GPU_MULTIARCH=${GPU_MULTIARCH:-yes}
BUILD_JOBS=${BUILD_JOBS:-$(nproc)}
EXTRA_CMAKE_ARGS=${EXTRA_CMAKE_ARGS:-}

args=(-G Ninja
      -D CMAKE_BUILD_TYPE=Release
      -D CMAKE_INSTALL_PREFIX="$PREFIX"
      -D BUILD_MPI="$WITH_MPI"
      -D BUILD_OMP="$WITH_OPENMP")

for pkg in $LAMMPS_PACKAGES; do
  args+=(-D "PKG_${pkg}=yes")
done

if [ "$WITH_OPENMP" = yes ]; then
  args+=(-D PKG_OPENMP=yes)
fi

if [ "$WITH_KOKKOS" = yes ]; then
  args+=(-D PKG_KOKKOS=yes)
  if [ "$WITH_OPENMP" = yes ]; then
    args+=(-D Kokkos_ENABLE_OPENMP=yes)
  else
    args+=(-D Kokkos_ENABLE_SERIAL=yes)
  fi
fi

if [ "$WITH_GPU" = yes ]; then
  args+=(-D PKG_GPU=yes -D GPU_API=cuda -D GPU_PREC="$GPU_PREC"
         -D GPU_ARCH="$GPU_ARCH" -D CUDA_BUILD_MULTIARCH="$GPU_MULTIARCH")
fi

# shellcheck disable=SC2206  # intentional word splitting of user supplied flags
args+=($EXTRA_CMAKE_ARGS)

echo "=== cmake ${args[*]}"
cmake -S "$SRC/cmake" -B "$BUILD" "${args[@]}"
cmake --build "$BUILD" -j "$BUILD_JOBS"
cmake --install "$BUILD"

# Record what the final (slim) image needs at run time: the Debian/Ubuntu
# packages that provide the shared libraries the executable is linked against.
# Resolving them here keeps the Dockerfile independent of the distribution
# release (package names such as libpng16-16 / libpng16-16t64 differ).
info="$PREFIX/share/lammps-docker"
mkdir -p "$info"
{ ldd "$PREFIX/bin/lmp" | awk '/=> \//{print $3}' | xargs -r realpath \
    | xargs -r dpkg-query -S 2>/dev/null | cut -d: -f1 | sort -u; } \
    > "$info/runtime-packages.txt" || true
OMPI_ALLOW_RUN_AS_ROOT=1 OMPI_ALLOW_RUN_AS_ROOT_CONFIRM=1 \
  "$PREFIX/bin/lmp" -h > "$info/lmp-help.txt" 2>&1 || true

echo "=== runtime packages needed:"
cat "$info/runtime-packages.txt"
