# gcc 16.2, GEOS 3.15.1 and zc, all built with the same compiler, for x86-64 and arm64.
#
#   docker build -t zenc-geo docker
#   docker run --rm -u "$(id -u):$(id -g)" -v "$PWD:/zenc-geo" zenc-geo ./tests.sh
#
# With Rust, for the comparisons (run.sh also needs hare-geo):
#
#   docker build -t zenc-geo:rust --target rust docker
#   docker run --rm -u "$(id -u):$(id -g)" -v "$PWD:/zenc-geo" -v "$PWD/../hare-geo:/hare-geo:ro" zenc-geo:rust ./run.sh
FROM gcc:16.2.0@sha256:806a70e45f87f28a7b559d9344395639c3a4498dc917228cb1d098456c292fd9 AS base

RUN apt-get update && apt-get install -y --no-install-recommends cmake python3 time && rm -rf /var/lib/apt/lists/*

RUN curl -fsSLO https://download.osgeo.org/geos/geos-3.15.1.tar.bz2 \
	&& echo "8eb6dc2ea78b00c2f5109c6b0dba9e028c60bad42d7b1b0cc9952b12dc71f571  geos-3.15.1.tar.bz2" | sha256sum -c \
	&& tar xjf geos-3.15.1.tar.bz2 \
	&& cmake -S geos-3.15.1 -B geos-build -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF \
	&& cmake --build geos-build -j "$(nproc)" && cmake --install geos-build && ldconfig \
	&& rm -r geos-3.15.1 geos-3.15.1.tar.bz2 geos-build

# The compiler, with the local correction for its issues #685 and #686.
COPY zenc-685-686.patch /tmp/
RUN git clone -q https://github.com/zenc-lang-ce/zenc.git /opt/zenc && cd /opt/zenc \
	&& git checkout -q 071746b2609c62c27a9a2039c9d14efd2927c8c5 && git apply /tmp/zenc-685-686.patch \
	&& make -j "$(nproc)"

# HOME: the user of "docker run -u" has no home directory.
ENV ZC=/opt/zenc/zc HOME=/tmp
WORKDIR /zenc-geo

FROM base AS rust
COPY --from=rust:1.100.1-trixie@sha256:d8efef4176c256ac3b3a94cb964ce570e37906df5a818b4e8a0993a886b5932f /usr/local/rustup /usr/local/rustup
COPY --from=rust:1.100.1-trixie@sha256:d8efef4176c256ac3b3a94cb964ce570e37906df5a818b4e8a0993a886b5932f /usr/local/cargo/bin /usr/local/cargo/bin
# CARGO_HOME: the downloaded crates stay in the mounted directory for the next run.
ENV RUSTUP_HOME=/usr/local/rustup CARGO_HOME=/zenc-geo/target/cargo PATH=/usr/local/cargo/bin:$PATH

# The default image is without Rust.
FROM base
