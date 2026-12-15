#!/bin/bash
#
# Smoke test for the images built by docker/build.sh.
#
#   docker/smoke-test.sh serial|mpi|openmp|gpu [--gpus]
#
# Checks that the executable starts, that the expected styles were compiled in,
# and that improper_style ring reproduces the reference energy of
# unittest/force-styles/tests/improper-ring.yaml in every variant the image
# offers (plain, /omp, /kk, MPI).  The repository is mounted read-only at /repo.
#
# --gpus   (gpu image) required: the gpu executable only starts when the NVIDIA
#          runtime provides the host's CUDA driver library.  Needs a host with an
#          NVIDIA GPU and the NVIDIA Container Toolkit.  Besides the checks above
#          it runs a real GPU job and compares it with the CPU.  Without --gpus
#          the gpu variant is skipped.
#
# Image name: ${LAMMPS_IMAGE:-lammps-fork}:<variant>
# Exit status: 0 if all checks passed, 1 otherwise.

set -uo pipefail
cd "$(dirname "$0")/.."
repo=$PWD

variant=${1:-}
shift || true
case "$variant" in
  serial|mpi|openmp|gpu) ;;
  *) sed -n '3,/^$/p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
use_gpu=no
for a in "$@"; do [ "$a" = --gpus ] && use_gpu=yes; done

# The gpu executable is linked against the host's CUDA driver library, which
# only exists inside the container when the NVIDIA runtime provides it.
if [ "$variant" = gpu ]; then
  if [ "$use_gpu" != yes ]; then
    echo "SKIP  the gpu image only starts with the NVIDIA runtime: re-run with --gpus on a host that has"
    echo "      an NVIDIA GPU, a driver and the NVIDIA Container Toolkit"
    exit 0
  fi
  export DOCKER_RUN_ARGS="--gpus all"
fi

image=${LAMMPS_IMAGE:-lammps-fork}:${variant}
ref_energy=31535.23771704055   # init_energy in improper-ring.yaml
tol=1e-9

passed=0
failed=0
report() {   # report <ok|fail> <description>
  if [ "$1" = ok ]; then echo "PASS  $2"; passed=$((passed + 1))
  else echo "FAIL  $2"; failed=$((failed + 1)); fi
}

run() {      # run <command...> inside the image (repo mounted read-only)
  docker run --rm -v "$repo":/repo:ro -w /tmp ${DOCKER_RUN_ARGS:-} "$image" "$@"
}

close() {    # close <a> <b> <relative tolerance>
  awk -v a="$1" -v b="$2" -v t="$3" 'BEGIN {
    d = a - b; if (d < 0) d = -d; m = (b < 0) ? -b : b
    exit !((m > 0 ? d / m : d) <= t) }'
}

ring_energy() {   # ring_energy <launcher/options...>: improper energy from the check input
  run "$@" -in /repo/docker/tests/in.ring-check -log none 2>&1 \
    | awk '/E_impro/ { getline; print $2; exit }'
}

# ---- 1. starts, prints a version, has the packages -------------------------
help_text=$(run lmp -h 2>&1)
if echo "$help_text" | grep -q "Large-scale Atomic/Molecular"; then
  report ok "lmp -h starts: $(echo "$help_text" | grep -m1 'Massively Parallel Simulator' | sed 's/^ *//; s/.*Simulator - //')"
else
  report fail "lmp -h did not start"; echo "$help_text" | head -5
fi

has_style() { echo "$help_text" | tr -s ' \n' '\n\n' | grep -qx -- "$1"; }
expect_styles() {
  for s in "$@"; do
    if has_style "$s"; then report ok "style compiled in: $s"; else report fail "style missing: $s"; fi
  done
}

# ---- 2. variant specific checks ---------------------------------------------
check_ring() {   # check_ring <label> <launcher/options...>
  local label=$1; shift
  local e
  e=$(ring_energy "$@")
  if [ -n "$e" ] && close "$e" "$ref_energy" "$tol"; then
    report ok "ring energy [$label] = $e"
  else
    report fail "ring energy [$label] = '${e:-none}' (reference $ref_energy)"
  fi
}

case "$variant" in
  serial)
    expect_styles ring
    check_ring "plain" lmp
    ;;
  mpi)
    expect_styles ring
    check_ring "plain" lmp
    check_ring "mpirun -np 2" mpirun -np 2 lmp
    ;;
  openmp)
    expect_styles ring ring/omp ring/kk
    check_ring "plain" lmp
    check_ring "-sf omp, 2 threads" lmp -sf omp -pk omp 2
    check_ring "-sf kk, 2 threads" lmp -k on t 2 -sf kk
    ;;
  gpu)
    expect_styles ring ring/omp lj/cut/gpu
    check_ring "plain" lmp
    check_ring "-sf omp, 2 threads" lmp -sf omp -pk omp 2
    check_ring "mpirun -np 2" mpirun -np 2 lmp
    ;;
esac

# ---- 3. GPU: a real device run, compared with the CPU ------------------------
if [ "$variant" = gpu ]; then
  melt=/repo/examples/melt/in.melt
  first_epair() { awk '/E_pair/ { getline; print $3; exit }'; }   # step-0 pair energy
  cpu=$(run lmp -in $melt -log none 2>&1 | first_epair)
  gpu_out=$(run lmp -sf gpu -pk gpu 1 -in $melt -log none 2>&1)
  gpu=$(echo "$gpu_out" | first_epair)
  if echo "$gpu_out" | grep -q "Using acceleration for lj/cut"; then
    report ok "GPU package is in use: $(echo "$gpu_out" | grep -m1 'Device [0-9]' | sed 's/^ *//' | cut -c1-80)"
  else
    report fail "GPU run did not use the GPU package"; echo "$gpu_out" | tail -8
  fi
  if [ -n "$cpu" ] && [ -n "$gpu" ] && close "$gpu" "$cpu" "${GPU_TOL:-1e-6}"; then
    report ok "melt step-0 pair energy: GPU $gpu vs CPU $cpu"
  else
    report fail "melt step-0 pair energy: GPU '${gpu:-none}' vs CPU '${cpu:-none}'"
  fi
fi

echo
echo "$variant: $passed passed, $failed failed"
[ "$failed" -eq 0 ]
