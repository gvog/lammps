# syntax=docker/dockerfile:1
#
# LAMMPS container images built from THIS repository checkout.
#
# The build context is the repository root, so a fresh clone is all that is
# needed.  Use docker/build.sh, or directly:
#
#   docker build -f docker/Dockerfile --target <variant> -t lammps-fork:<variant> .
#
# Targets:
#   serial   no MPI, no threads
#   mpi      MPI (OpenMPI)
#   openmp   OpenMP threads: OPENMP package + KOKKOS package (OpenMP backend)
#   gpu      MPI + OpenMP + GPU package (CUDA); needs the NVIDIA Container
#            Toolkit on the host to run (docker run --gpus all ...)
#   devel    the CPU toolchain only (no LAMMPS), e.g. for development
#
# Build arguments (all optional, see docker/README.md):
#   BASE_IMAGE=ubuntu:24.04      any Ubuntu/Debian image (debian:12, debian:13)
#   LAMMPS_PACKAGES="KSPACE MOLECULE EXTRA-MOLECULE REACTION"
#   WITH_KOKKOS_OPENMP=yes       set to "no" to drop KOKKOS from the openmp image
#   CUDA_VERSION / CUDA_UBUNTU   CUDA base image used by the gpu target
#   GPU_PREC=double  GPU_MULTIARCH=yes  GPU_ARCH=sm_89
#   BUILD_JOBS, EXTRA_CMAKE_ARGS

ARG BASE_IMAGE=ubuntu:24.04
ARG CUDA_VERSION=12.6.3
ARG CUDA_UBUNTU=24.04
ARG LAMMPS_PACKAGES="KSPACE MOLECULE EXTRA-MOLECULE REACTION"
ARG WITH_KOKKOS_OPENMP=yes
ARG GIT_REVISION=unknown

# ---------------------------------------------------------------------------
# CPU build environment (also usable on its own: --target devel)
# ---------------------------------------------------------------------------
FROM ${BASE_IMAGE} AS devel
ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
        build-essential cmake ninja-build pkg-config ca-certificates git python3 \
        libfftw3-dev libjpeg-dev libpng-dev zlib1g-dev \
        libopenmpi-dev openmpi-bin \
 && rm -rf /var/lib/apt/lists/*
COPY docker/lammps-cmake.sh /usr/local/bin/lammps-cmake.sh
WORKDIR /src

# ---------------------------------------------------------------------------
# Compile the three CPU variants.  The source copy is shared between them.
# ---------------------------------------------------------------------------
FROM devel AS source
COPY . /src

FROM source AS build-serial
ARG LAMMPS_PACKAGES
ENV WITH_MPI=no WITH_OPENMP=no WITH_KOKKOS=no
ARG BUILD_JOBS
ARG EXTRA_CMAKE_ARGS
RUN lammps-cmake.sh

FROM source AS build-mpi
ARG LAMMPS_PACKAGES
ENV WITH_MPI=yes WITH_OPENMP=no WITH_KOKKOS=no
ARG BUILD_JOBS
ARG EXTRA_CMAKE_ARGS
RUN lammps-cmake.sh

FROM source AS build-openmp
ARG LAMMPS_PACKAGES
ARG WITH_KOKKOS_OPENMP
ENV WITH_MPI=no WITH_OPENMP=yes
ARG BUILD_JOBS
ARG EXTRA_CMAKE_ARGS
RUN WITH_KOKKOS="${WITH_KOKKOS_OPENMP}" lammps-cmake.sh

# ---------------------------------------------------------------------------
# Slim runtime base for the CPU variants: only the shared libraries that the
# executable needs are installed on top of it (see lammps-cmake.sh).
# ---------------------------------------------------------------------------
FROM ${BASE_IMAGE} AS runtime-cpu
ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates \
 && rm -rf /var/lib/apt/lists/* \
 && useradd --create-home --shell /bin/bash lammps \
 && mkdir /work && chown lammps /work

FROM runtime-cpu AS serial
ARG GIT_REVISION
COPY --from=build-serial /opt/lammps /opt/lammps
RUN apt-get update \
 && xargs -a /opt/lammps/share/lammps-docker/runtime-packages.txt \
        apt-get install -y --no-install-recommends \
 && rm -rf /var/lib/apt/lists/*
ENV PATH=/opt/lammps/bin:${PATH} \
    LAMMPS_POTENTIALS=/opt/lammps/share/lammps/potentials
LABEL org.opencontainers.image.title="LAMMPS (serial)" \
      org.opencontainers.image.revision="${GIT_REVISION}"
USER lammps
WORKDIR /work
CMD ["lmp", "-h"]

FROM runtime-cpu AS mpi
ARG GIT_REVISION
COPY --from=build-mpi /opt/lammps /opt/lammps
RUN apt-get update \
 && apt-get install -y --no-install-recommends openmpi-bin \
 && xargs -a /opt/lammps/share/lammps-docker/runtime-packages.txt \
        apt-get install -y --no-install-recommends \
 && rm -rf /var/lib/apt/lists/*
# allow `docker run -u 0 ... mpirun` as well; containers are single-user anyway
ENV PATH=/opt/lammps/bin:${PATH} \
    LAMMPS_POTENTIALS=/opt/lammps/share/lammps/potentials \
    OMPI_ALLOW_RUN_AS_ROOT=1 OMPI_ALLOW_RUN_AS_ROOT_CONFIRM=1
LABEL org.opencontainers.image.title="LAMMPS (MPI)" \
      org.opencontainers.image.revision="${GIT_REVISION}"
USER lammps
WORKDIR /work
CMD ["lmp", "-h"]

FROM runtime-cpu AS openmp
ARG GIT_REVISION
COPY --from=build-openmp /opt/lammps /opt/lammps
RUN apt-get update \
 && xargs -a /opt/lammps/share/lammps-docker/runtime-packages.txt \
        apt-get install -y --no-install-recommends \
 && rm -rf /var/lib/apt/lists/*
ENV PATH=/opt/lammps/bin:${PATH} \
    LAMMPS_POTENTIALS=/opt/lammps/share/lammps/potentials
LABEL org.opencontainers.image.title="LAMMPS (OpenMP)" \
      org.opencontainers.image.revision="${GIT_REVISION}"
USER lammps
WORKDIR /work
CMD ["lmp", "-h"]

# ---------------------------------------------------------------------------
# GPU variant (NVIDIA CUDA): MPI + OpenMP + GPU package
# ---------------------------------------------------------------------------
FROM nvidia/cuda:${CUDA_VERSION}-devel-ubuntu${CUDA_UBUNTU} AS gpu-devel
ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
        build-essential cmake ninja-build pkg-config ca-certificates git python3 \
        libfftw3-dev libjpeg-dev libpng-dev zlib1g-dev \
        libopenmpi-dev openmpi-bin \
 && rm -rf /var/lib/apt/lists/*
COPY docker/lammps-cmake.sh /usr/local/bin/lammps-cmake.sh
WORKDIR /src
COPY . /src

FROM gpu-devel AS build-gpu
ARG LAMMPS_PACKAGES
ARG GPU_PREC=double
ARG GPU_MULTIARCH=yes
ARG GPU_ARCH=sm_89
ARG BUILD_JOBS
ARG EXTRA_CMAKE_ARGS
ENV WITH_MPI=yes WITH_OPENMP=yes WITH_KOKKOS=no WITH_GPU=yes
RUN lammps-cmake.sh

# The "base" CUDA image is enough at run time: the executable only needs the
# host's libcuda (injected by the NVIDIA Container Toolkit), not cuBLAS & co,
# which the "runtime" image would add (+2 GB).
FROM nvidia/cuda:${CUDA_VERSION}-base-ubuntu${CUDA_UBUNTU} AS gpu
ARG GIT_REVISION
ARG DEBIAN_FRONTEND=noninteractive
COPY --from=build-gpu /opt/lammps /opt/lammps
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates openmpi-bin \
 && xargs -a /opt/lammps/share/lammps-docker/runtime-packages.txt \
        apt-get install -y --no-install-recommends \
 && rm -rf /var/lib/apt/lists/* \
 && useradd --create-home --shell /bin/bash lammps \
 && mkdir /work && chown lammps /work
ENV PATH=/opt/lammps/bin:${PATH} \
    LAMMPS_POTENTIALS=/opt/lammps/share/lammps/potentials \
    OMPI_ALLOW_RUN_AS_ROOT=1 OMPI_ALLOW_RUN_AS_ROOT_CONFIRM=1
LABEL org.opencontainers.image.title="LAMMPS (GPU, CUDA)" \
      org.opencontainers.image.revision="${GIT_REVISION}"
USER lammps
WORKDIR /work
# the entrypoint of the NVIDIA base image only prints a license banner to stdout
ENTRYPOINT []
CMD ["lmp", "-h"]
