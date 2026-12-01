FROM ubuntu:24.04

ARG DEBIAN_FRONTEND=noninteractive
ARG JOBS=2
ARG SPIKE_COMMIT=982f078e65ab52d5d9a91248c2178f5399df7783
ARG PK_COMMIT=9c61d29846d8521d9487a57739330f9682d5b542

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential git ca-certificates autoconf automake libtool \
    device-tree-compiler libboost-regex-dev libboost-system-dev \
    libsystemc-dev gcc-riscv64-linux-gnu g++-riscv64-linux-gnu \
    binutils-riscv64-linux-gnu libc6-dev-riscv64-cross \
    python3 python3-numpy python3-matplotlib file \
    && rm -rf /var/lib/apt/lists/*

ENV RISCV=/opt/riscv
ENV PATH="/opt/riscv/bin:${PATH}"

WORKDIR /opt/src
RUN git clone https://github.com/riscv-software-src/riscv-isa-sim.git \
    && cd riscv-isa-sim && git checkout "$SPIKE_COMMIT" \
    && git submodule update --init --recursive
RUN git clone https://github.com/riscv-software-src/riscv-pk.git \
    && cd riscv-pk && git checkout "$PK_COMMIT"

COPY . /opt/risc-project
RUN JOBS="$JOBS" bash /opt/risc-project/scripts/build_all.sh

WORKDIR /work
CMD ["/bin/bash"]
