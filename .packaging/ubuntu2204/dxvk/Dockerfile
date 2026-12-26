FROM foundationubuntu2204

RUN apt-get update && apt-get install -y --no-install-recommends python3-pip && \
    pip3 install --upgrade meson && \
    rm -rf /var/lib/apt/lists/*

RUN rm -rf /opt/dxvk; mkdir -p /opt/dxvk/output
COPY ./ /opt/dxvk/
RUN ls -la /opt/dxvk/
ENV PATH="/opt/bylaws-llvm-mingw-20240929-ucrt-ubuntu-20.04-x86_64/bin:$PATH"
ARG DXVK_VERSION
RUN cd /opt/dxvk; ./package-release.sh "${DXVK_VERSION}" /opt/dxvk/output
