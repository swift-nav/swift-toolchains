#!/bin/bash

# Downloads the Debian blas and lapack packages and repackages their static
# libraries into a standalone tarball suitable for cc_import consumption.
#
# Usage:
#   blas-lapack-packager.sh {amd64,arm64}

set -o nounset
set -o errexit

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"

DISTRO=debian
DISTRO_VERSION=13
RELEASE=trixie
VERSION=3.12.1-6
ARCHIVE_URL="https://snapshot.debian.org/archive/debian/20261201T000000Z/pool/main/l/lapack"

SetEnvironmentVariables() {
  case $ARCH in
    amd64)
      TRIPLE=x86_64-linux-gnu
      BLAS_SHA256=14c7a43c849ddca01f5650983c431be943daa28389e03c59884e827cb8d8cf34
      LAPACK_SHA256=1ba8db2690012d7526b8d842b0c97839a94570647772971cbd3d18fe7443957c
      ;;
    arm64)
      TRIPLE=aarch64-linux-gnu
      BLAS_SHA256=6753a1a0b52308657157d0c1b7ec5c6ce413cbef1704c5ca9dda10bf1b026121
      LAPACK_SHA256=05cbe8e13a1c8ebdd01f0e92ed6727ef462fd599312836a7f0a564e15f2bbf13
      ;;
    *)
      echo "ERROR: Unsupported architecture: $ARCH"
      echo "Usage: $0 {amd64,arm64}"
      exit 1
      ;;
  esac

  BUILD_DIR="${SCRIPT_DIR}/out/sysroot-build/${RELEASE}"
  INSTALL_ROOT="${BUILD_DIR}/${RELEASE}_${ARCH}_staging"
  TARBALL="${BUILD_DIR}/${DISTRO}_${RELEASE}_${ARCH}_blas_lapack.tar.xz"
}

# Pinned hashes stand in for the Release/Packages GPG chain sysroot-creator.sh uses.
ExtractPackage() {
  local package="$1" sha256="$2"
  local deb="${BUILD_DIR}/${package}_${VERSION}_${ARCH}.deb"
  local tmp="${BUILD_DIR}/${package}_${ARCH}_deb"

  curl -fsSL -o "${deb}" "${ARCHIVE_URL}/${package}_${VERSION}_${ARCH}.deb"
  echo "${sha256}  ${deb}" | sha256sum -c -

  rm -rf "${tmp}"
  mkdir -p "${tmp}"
  (cd "${tmp}" && ar x "${deb}")
  tar -xf "${tmp}"/data.tar.* -C "${INSTALL_ROOT}"
}

WritePurl() {
  local name="$1" package="$2" output="$3"
  echo "${name}_PURL = \"pkg:deb/${DISTRO}/${package}@${VERSION//+/%2B}?arch=${ARCH}&distro=${DISTRO}-${DISTRO_VERSION}&upstream=lapack\"" >> "${output}"
}

PackageBlasLapack() {
  rm -rf "${INSTALL_ROOT}"
  mkdir -p "${INSTALL_ROOT}"
  ExtractPackage libblas-dev "${BLAS_SHA256}"
  ExtractPackage liblapack-dev "${LAPACK_SHA256}"

  local lib_src="${INSTALL_ROOT}/usr/lib/${TRIPLE}"
  local stage="${BUILD_DIR}/blas_lapack_${ARCH}_stage"

  rm -rf "${stage}"
  mkdir -p "${stage}/lib" "${stage}/include"

  # Static libs (from blas/ and lapack/ subdirs placed there by the deb)
  cp "${lib_src}/blas/libblas.a"     "${stage}/lib/"
  cp "${lib_src}/lapack/liblapack.a" "${stage}/lib/"

  # Consumers read the purls here, so SBOMs cannot drift from the libraries.
  WritePurl BLAS libblas-dev "${stage}/purl.bzl"
  WritePurl LAPACK liblapack-dev "${stage}/purl.bzl"

  echo "Creating ${TARBALL}"
  tar -I "xz -9 -T0" -cf "${TARBALL}" -C "${stage}" .
  echo "Done: ${TARBALL}"
}

if [ $# -ne 1 ]; then
  echo "Usage: $0 {amd64,arm64}"
  exit 1
fi

ARCH=$1
SetEnvironmentVariables
mkdir -p "${BUILD_DIR}"
PackageBlasLapack
