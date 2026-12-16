# LAMMPS container images

Build ready-to-use LAMMPS images (serial, MPI, OpenMP, GPU/CUDA) from this
repository. All images are built on Ubuntu 24.04, so they share one set of
libraries (and one Open MPI version, 4.1.6). The libraries come from the
container, so the result does not depend on what is installed on the host. The
build uses the source of the checkout you are in; nothing is downloaded except
the base image and distribution packages.

## Quick start

```bash
git clone --branch stable https://github.com/gvog/lammps.git && cd lammps
docker/build.sh serial            # or: mpi | openmp | gpu | devel | all
docker run --rm lammps-fork:serial lmp -h
```

The `docker/` folder is on the `stable` branch. The repository's default branch
is `develop`, which does not have it, so a plain `git clone` is not enough.

Requirements: Docker 23 or newer (BuildKit is its default builder). For the `gpu` image the
*host* also needs an NVIDIA driver and the
[NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/).

## The images

Images are tagged `lammps-fork:<variant>` (change the name with `LAMMPS_IMAGE`).

| Variant  | Contents | Size arm64 / x86_64* |
|----------|----------|-------|
| `serial` | no MPI, no threads | 243 / 299 MB |
| `mpi`    | MPI (OpenMPI) | 321 / 684 MB |
| `openmp` | OpenMP threads: OPENMP package and KOKKOS package (OpenMP backend) | 267 / 336 MB |
| `gpu`    | MPI + OpenMP + GPU package (CUDA, double precision, kernels for all GPU architectures) | - / 943 MB |
| `devel`  | the CPU toolchain only (compilers, CMake, FFTW, MPI) - no LAMMPS | 691 MB / - |

\* The x86_64 MPI image is larger because Ubuntu's `openmpi-bin` pulls in more
fabric libraries there.

Every image is Ubuntu 24.04. The `gpu` image starts from NVIDIA's CUDA image,
which is also Ubuntu 24.04 but a slightly older point release (24.04.1 instead
of 24.04.5, with CUDA 12.6.3); it uses the same package repositories and the same
Open MPI.

All LAMMPS images contain the packages `KSPACE MOLECULE EXTRA-MOLECULE REACTION`
(plus `OPENMP`/`KOKKOS`/`GPU` where stated). Add more with `LAMMPS_PACKAGES`
(see below). The executable is `lmp`, installed in `/opt/lammps/bin` (on the
`PATH`); the interatomic potentials are in `/opt/lammps/share/lammps/potentials`
(`LAMMPS_POTENTIALS` is set) and the benchmark inputs in `.../share/lammps/bench`.
Containers run as the unprivileged user `lammps` in `/work`.

The binaries are generic builds (no `-march=native`), so an image runs on any
CPU of the same architecture. CPU images are built for the architecture of the
machine that builds them (x86_64 or arm64); the `gpu` image is `linux/amd64`.

## Running

Mount your working directory on `/work` and run as yourself, so that the output
files belong to you:

```bash
run="docker run --rm -u $(id -u):$(id -g) -v $PWD:/work"

$run lammps-fork:serial lmp -in in.melt
$run lammps-fork:mpi    mpirun -np 4 lmp -in in.melt        # add --oversubscribe for more ranks than cores
$run lammps-fork:openmp lmp -sf omp -pk omp 4 -in in.melt   # OPENMP package styles (/omp)
$run lammps-fork:openmp lmp -k on t 4 -sf kk -in in.melt    # KOKKOS package styles (/kk)
$run --gpus all lammps-fork:gpu lmp -sf gpu -pk gpu 1 -in in.melt
$run --gpus all lammps-fork:gpu mpirun -np 2 lmp -sf gpu -pk gpu 1 -in in.melt
```

The `gpu` executable is linked against the host's CUDA driver library, which
the NVIDIA runtime injects into the container: it only starts with `--gpus`.

## Checking an image

```bash
docker/smoke-test.sh openmp            # or serial | mpi
docker/smoke-test.sh gpu --gpus        # needs an NVIDIA GPU on the host
```

The test starts `lmp`, checks that the expected styles are compiled in and that
`improper_style ring` reproduces the reference energy of
`unittest/force-styles/tests/improper-ring.yaml` in every variant of the image
(plain, `/omp`, `/kk`, MPI). For the GPU image it also runs a job on the GPU and
compares it with the CPU. The checkout is mounted read-only, so run it from a
complete clone.

## Customizing the build

Set environment variables for `docker/build.sh` (or pass `--build-arg` to
`docker build`):

| Variable | Meaning | Default |
|----------|---------|---------|
| `BASE_IMAGE` | base of the CPU images (`serial`, `mpi`, `openmp`, `devel`). Keep the default for a uniform set of images. Debian (`debian:12`, `debian:13`) also builds, but is an unsupported option: it was only checked on arm64, and Debian 13 brings Open MPI 5 instead of 4. The `gpu` image always uses NVIDIA's Ubuntu 24.04 based CUDA image | `ubuntu:24.04` |
| `LAMMPS_PACKAGES` | space separated package list, e.g. `"KSPACE MOLECULE RIGID"` | `KSPACE MOLECULE EXTRA-MOLECULE REACTION` |
| `EXTRA_CMAKE_ARGS` | more CMake flags | |
| `WITH_KOKKOS_OPENMP` | `no` leaves KOKKOS out of the `openmp` image (faster build) | `yes` |
| `CUDA_VERSION`, `CUDA_UBUNTU` | CUDA base image of `gpu`. The host driver must support this CUDA version | `12.6.3`, `24.04` |
| `GPU_PREC` | `double`, `mixed` or `single` | `double` |
| `GPU_MULTIARCH`, `GPU_ARCH` | `GPU_MULTIARCH=no` builds the CUDA kernels only for `GPU_ARCH` (e.g. `sm_89`): much faster to build, runs only on that architecture | `yes` |
| `BUILD_JOBS` | parallel compile jobs | all cores |
| `LAMMPS_IMAGE` | image name prefix | `lammps-fork` |
| `PLATFORM` | e.g. `linux/amd64` | host platform |
| `DOCKER_BUILD_ARGS` | extra `docker build` options, e.g. `--no-cache` | |

```bash
LAMMPS_IMAGE=my-lammps docker/build.sh mpi           # another image name
GPU_MULTIARCH=no GPU_ARCH=sm_89 docker/build.sh gpu
LAMMPS_PACKAGES="KSPACE MOLECULE EXTRA-MOLECULE REACTION RIGID MANYBODY" docker/build.sh all
```

## Developing with the `devel` image

`devel` has the toolchain but not LAMMPS. Mount the source and build in the
container, keeping the build directory out of your tree:

```bash
docker/build.sh devel
docker run --rm -it -v "$PWD":/src:ro lammps-fork:devel bash
#   cmake -S /src/cmake -B /tmp/build -G Ninja -D PKG_MOLECULE=yes && cmake --build /tmp/build
```

## What has been tested

`docker/smoke-test.sh` passes for:

| Image | Platform |
|-------|----------|
| `serial`, `mpi`, `openmp` on Ubuntu 24.04 | arm64 (Apple M2 Max) and x86_64 |
| `gpu` (CUDA 12.6.3, Ubuntu 24.04) | x86_64, NVIDIA RTX 5000 Ada, driver 580 |

On that GPU the full `examples/melt` run (250 steps) gives thermo output
identical to the CPU in every printed digit, with 1 rank and with 2 MPI ranks
sharing the card. Not tested: other GPU models, other drivers or CUDA versions.

Optional Debian bases (unsupported, see `BASE_IMAGE`) also passed on arm64:
`openmp` on Debian 12 and `mpi` on Debian 13 (Open MPI 5.0.7).

## Notes

* **Ring improper in this fork.** `improper_style ring` (and `ring/omp`,
  `ring/kk`) takes the cosine of the interior angle at the central atom;
  coefficients from the upstream convention need `theta0 -> 180 - theta0`. See
  `doc/src/improper_ring.rst`.
* **Not included:** the KOKKOS CUDA backend (`gpu` uses the GPU package), the
  Python module, and the LAMMPS tools.
* **GPU image license:** it is based on NVIDIA's `nvidia/cuda` image, whose
  contents are subject to NVIDIA's license terms.
* The image records the commit it was built from in the label
  `org.opencontainers.image.revision` (`docker inspect`).

## Progress log

Status as of 2026-12-16. This section records how the container setup came
about, what was verified and what is still open, so that work can be resumed
without the original conversation.

### Where the fork stands

* The fork's `stable` branch is upstream `stable_30Sep2026_update2` plus the
  fork's own changes, merged (no history rewrite). The upstream repository was
  only read, never written.
* The fork's `improper_style ring` uses the cosine of the interior angle at the
  central atom, so `theta0(fork) = 180 - theta0(upstream)`. `ring`, `ring/omp`
  and `ring/kk` implement the same convention and give identical energies,
  forces and virial. The unit test `unittest/force-styles/tests/improper-ring.yaml`
  and `doc/src/improper_ring.rst` match it.
* The old `cal_Dtilde` clamp, which broke the forces in `nano`, `si` and `cgs`
  units, was removed.

### What was built

| File | Purpose |
|------|---------|
| `Dockerfile` | one multi-target file: `serial`, `mpi`, `openmp`, `gpu`, `devel` |
| `Dockerfile.dockerignore` | allow-list build context (about 140 MB: `cmake`, `src`, `lib`, `potentials`, `python`, `bench`, `doc/lammps.1`), no `.git` |
| `lammps-cmake.sh` | the one CMake configure/build/install script used by every target, driven by environment variables |
| `build.sh` | `docker/build.sh serial\|mpi\|openmp\|gpu\|devel\|all`, tags `lammps-fork:<variant>` |
| `smoke-test.sh`, `tests/in.ring-check` | start-up, style availability, ring energy against the reference, GPU against CPU |

### Design decisions

* **Build context is the checkout.** A fresh clone is all that is needed, and the
  image contains exactly the source you are looking at.
* **Slim, distribution-independent runtime images.** The build script lists the
  shared libraries the executable needs (`ldd`, then `dpkg-query -S`) and the
  runtime stage installs only those packages. This is why the same Dockerfile
  also builds on a Debian base, although all images use Ubuntu 24.04.
* **One operating system for all images** (2026-12-16): every image is Ubuntu 24.04,
  so the libraries and the Open MPI version (4.1.6) are the same everywhere.
  The Debian bases that were tried earlier were portability checks only.
* **Generic binaries** (no `-march=native`), so an image runs on any CPU of its
  architecture. Containers run as the unprivileged user `lammps` in `/work`.
* **GPU image.** Built in `nvidia/cuda:<ver>-devel-ubuntu<ver>`, run from the much
  smaller `...-base-...` image (943 MB instead of 4.5 GB), because the executable
  only needs the host's `libcuda`. `ENTRYPOINT []` suppresses NVIDIA's license
  banner on stdout. With CUDA 12 or newer the kernels are built for all GPU
  architectures (`-arch=all`).
* **KOKKOS** is in the `openmp` image with its OpenMP backend. The KOKKOS CUDA
  backend needs `nvcc_wrapper` or Clang and was left out.

### Verification (all `docker/smoke-test.sh` runs passed)

| Image | Platform | Result |
|-------|----------|--------|
| `serial` | Ubuntu 24.04, arm64 and x86_64 | 3 checks passed |
| `mpi` | Ubuntu 24.04, arm64 and x86_64 | 4 checks passed |
| `openmp` | Ubuntu 24.04, arm64 and x86_64 | 7 checks passed: `ring`, `ring/omp`, `ring/kk` all give 31535.23771704055 |
| `openmp` | Debian 12, arm64 (optional base, unsupported) | passed |
| `mpi` | Debian 13 (Open MPI 5.0.7), arm64 (optional base, unsupported) | passed, no warnings with 4 ranks |
| `gpu` | CUDA 12.6.3, RTX 5000 Ada, driver 580, x86_64 | 9 checks passed |
| `serial`, `mpi`, `openmp` (and `gpu` on x86_64) built from a fresh `git clone --branch stable` of the fork (commit 68b390c) | arm64 (Apple M2 Max) and x86_64 with the RTX 5000 Ada | all passed (3, 4, 7 and 9 checks); the revision label holds the commit |

On the GPU the `examples/melt` run (250 steps) matches the CPU in every printed
digit, with 1 and with 2 MPI ranks sharing the card (0.075 s against 0.225 s on
the CPU).

The ring styles were also checked outside Docker with the repository's own
`ImproperStyle:ring` unit test (OPENMP and KOKKOS enabled) and with
finite-difference force, virial, newton_bond, MPI x threads and unit-system
tests.

### Problems met along the way

| Symptom | Cause and fix |
|---------|---------------|
| CMake: "LAMMPS requires Python 3.6 or later" | `python3` added to the build stages |
| install: cannot find `/src/doc/lammps.1`, then `/src/bench` | both added to the allow-list in `Dockerfile.dockerignore` |
| GPU image: `lmp` exits with 127 | `libcuda.so.1` only exists with `--gpus`; documented, and the smoke test skips cleanly without it |
| GPU image was 4.5 GB | `-runtime-` base brought cuBLAS and friends; switched to `-base-` |
| NVIDIA banner mixed into `lmp` output | `ENTRYPOINT []` |
| macOS native build: OpenMP link error | Apple clang needs Homebrew `libomp` passed explicitly (see `easy_build.sh`) |
| macOS bash 3.2 and `set -u` with an empty array | use `${arr[@]+"${arr[@]}"}` |
| `git clone` of the fork has no `docker/` folder | the default branch is `develop`; `docker/` is on `stable`, so the quick start uses `--branch stable` |

### Not done yet

* **Other GPUs, drivers and CUDA versions.** Only the RTX 5000 Ada with driver 580
  and CUDA 12.6.3 was tried. Other GPUs should work through the all-architecture
  build; older drivers need a lower `CUDA_VERSION`.
* **KOKKOS with the CUDA backend** as a fifth image (needs `nvcc_wrapper` and gcc).
* **Not included:** the Python module, the LAMMPS tools, a documentation build.
* **Native build scripts.** The edits to `easy_build.sh` (OpenMP, KOKKOS and the
  macOS `libomp` block) and `easy_build_gpu.sh` (OpenMP, KOKKOS on the CPU) were
  not re-tested after the last rewrite and are not committed. Docker is the
  intended way to build; decide whether to keep, finish or drop them.

### Resuming

```bash
docker/build.sh all                       # serial, mpi, openmp (+ gpu on x86_64)
docker/smoke-test.sh openmp               # or serial | mpi
docker/smoke-test.sh gpu --gpus           # on a host with an NVIDIA GPU
```
