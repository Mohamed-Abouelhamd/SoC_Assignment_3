FROM ubuntu:24.04

ARG DEBIAN_FRONTEND=noninteractive

# Development tools, SystemC, RISC-V compiler, and plotting tools.
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential git ca-certificates \
    cmake pkg-config autoconf automake libtool \
    device-tree-compiler \
    libboost-regex-dev libboost-system-dev \
    libsystemc-dev \
    gcc-riscv64-linux-gnu g++-riscv64-linux-gnu \
    binutils-riscv64-linux-gnu libc6-dev-riscv64-cross \
    python3 python3-numpy python3-matplotlib \
    file nano \
    && rm -rf /var/lib/apt/lists/*

ENV RISCV=/opt/riscv
ENV PATH="/opt/riscv/bin:${PATH}"

# Download and build Spike.
WORKDIR /opt/src

RUN git clone --recursive \
    https://github.com/riscv-software-src/riscv-isa-sim.git

WORKDIR /opt/src/riscv-isa-sim/build

RUN ../configure --prefix=/opt/riscv \
    && make -j2 \
    && make install

# Download and build the RISC-V proxy kernel.
WORKDIR /opt/src

RUN git clone \
    https://github.com/riscv-software-src/riscv-pk.git

WORKDIR /opt/src/riscv-pk/build

RUN ../configure \
    --prefix=/opt/riscv \
    --host=riscv64-linux-gnu \
    --with-arch=rv64gc \
    --with-abi=lp64d \
    && make -j2 \
    && install -m 0755 pk /opt/riscv/bin/pk

WORKDIR /work

CMD ["/bin/bash"]