# LanguageTool server for Talking With Tito's grammar check, with fastText
# language detection (as on the old server). Build context: the repository root.
# Downloads are pinned by sha256.

FROM docker.io/library/debian:trixie-slim AS fetch
ARG LT_VERSION=6.6
ARG LT_SHA256=53600506b399bb5ffe1e4c8dec794fd378212f14aaf38ccef9b6f89314d11631
ARG FASTTEXT_VERSION=0.9.2
ARG FASTTEXT_SHA256=7ea4edcdb64bfc6faaaec193ef181bdc108ee62bb6a04e48b2e80b639a99e27e
ARG LID_SHA256=7e69ec5451bc261cc7844e49e4792a85d7f09c06789ec800fc4a44aec362764e
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl unzip g++ make \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /build
RUN curl -fsSL -o lt.zip "https://languagetool.org/download/LanguageTool-${LT_VERSION}.zip" \
 && echo "${LT_SHA256}  lt.zip" | sha256sum -c - \
 && unzip -q lt.zip && mv "LanguageTool-${LT_VERSION}" /opt/languagetool \
 && curl -fsSL -o ft.tar.gz "https://github.com/facebookresearch/fastText/archive/refs/tags/v${FASTTEXT_VERSION}.tar.gz" \
 && echo "${FASTTEXT_SHA256}  ft.tar.gz" | sha256sum -c - \
 && tar xzf ft.tar.gz \
 # Flags replace the Makefile's: -include cstdint for newer g++, and no
 # -march=native, so the binary runs on any x86-64 machine, not just the builder.
 && make -C "fastText-${FASTTEXT_VERSION}" -j"$(nproc)" \
      CXXFLAGS="-pthread -std=c++11 -O3 -funroll-loops -DNDEBUG -include cstdint" \
 && install -m 755 "fastText-${FASTTEXT_VERSION}/fasttext" /opt/languagetool/fasttext \
 && curl -fsSL -o /opt/languagetool/lid.176.bin https://dl.fbaipublicfiles.com/fasttext/supervised-models/lid.176.bin \
 && echo "${LID_SHA256}  /opt/languagetool/lid.176.bin" | sha256sum -c -

FROM docker.io/library/eclipse-temurin:21.0.9_10-jre-noble
COPY --from=fetch /opt/languagetool /opt/languagetool
COPY deploy/containers/languagetool.properties /opt/languagetool/server.properties
RUN useradd --system --uid 1001 --home-dir /opt/languagetool --shell /usr/sbin/nologin lt
WORKDIR /opt/languagetool
USER lt
EXPOSE 8082
# --public: listen on all addresses inside the container (the network is
# private; nothing publishes this port on the host).
CMD ["java", "-Xmx1g", "-cp", "languagetool-server.jar", "org.languagetool.server.HTTPServer", \
     "--config", "server.properties", "--port", "8082", "--public"]
