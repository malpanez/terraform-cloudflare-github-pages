# syntax=docker/dockerfile:1.29@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
ARG BASE_IMAGE=debian:trixie-20261104-slim@sha256:a72b4433de1cf7d6bae0c4cee74d0547f58601a643b3375f070c51600d63b6b2

FROM --platform=$BUILDPLATFORM ${BASE_IMAGE} AS fetch
ARG TARGETARCH

# Versions are pinned to releases at least 14 days old. Every download is verified against a
# per-arch SHA-256 recorded here, copied from the upstream checksum file (age publishes none:
# computed from the tarball and cross-checked with the GitHub release asset digest).
# Recompute all hashes on every version bump.
# renovate: datasource=github-releases depName=hashicorp/terraform extractVersion=^v(?<version>.*)$
ARG TERRAFORM_VERSION=1.17.2
ARG TERRAFORM_SHA256_AMD64=e6f16b2f0b137ee5729caa8c4e79a3bae4ee261acd198a1fcfa8584a6296605b
ARG TERRAFORM_SHA256_ARM64=858e08c181a76b6b223e8c767a8e983922eebe2d062db949a2de66ce040c368c
# renovate: datasource=github-releases depName=terraform-linters/tflint extractVersion=^v(?<version>.*)$
ARG TFLINT_VERSION=0.66.0
ARG TFLINT_SHA256_AMD64=22be11cadc25cd02401e94c0ccc91aa63467debb8485c2a755d98f4c0a9d1e2e
ARG TFLINT_SHA256_ARM64=1105a0a5ddee7cdac7957a3475571a946b839192ea1bc0c722c6c4686001067e
# renovate: datasource=github-releases depName=getsops/sops extractVersion=^v(?<version>.*)$
ARG SOPS_VERSION=3.13.3
ARG SOPS_SHA256_AMD64=e5bec3346a873ae91d871550f3e698c1aad962aff462a080e40f25fde17fef6b
ARG SOPS_SHA256_ARM64=53b0abacd38ef1b12a66d6c100956691b9cefce018d91f81e73ddf7438b94d77
# renovate: datasource=github-releases depName=FiloSottile/age extractVersion=^v(?<version>.*)$
ARG AGE_VERSION=1.3.2
ARG AGE_SHA256_AMD64=cbe24006683f8eb669266162894b9a522a1af52f2665fbc63a4bb032ed26ac10
ARG AGE_SHA256_ARM64=6b8dc4333c53a5a57c9e5834e3a48f92605d7154014cd07269ff3327db5d37f4

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

COPY .devcontainer/install_age.sh /tmp/install_age.sh

# hadolint ignore=DL3008
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl unzip \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

RUN set -eux; \
    case "${TARGETARCH}" in \
      amd64) \
        ARCH=amd64; \
        TF_SHA="${TERRAFORM_SHA256_AMD64}"; \
        TFL_SHA="${TFLINT_SHA256_AMD64}"; \
        SOPS_SHA="${SOPS_SHA256_AMD64}"; \
        AGE_SHA="${AGE_SHA256_AMD64}" ;; \
      arm64) \
        ARCH=arm64; \
        TF_SHA="${TERRAFORM_SHA256_ARM64}"; \
        TFL_SHA="${TFLINT_SHA256_ARM64}"; \
        SOPS_SHA="${SOPS_SHA256_ARM64}"; \
        AGE_SHA="${AGE_SHA256_ARM64}" ;; \
      *) echo "Unsupported architecture: ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    fetch() { curl --proto =https --tlsv1.2 -fsSL --retry 5 --retry-delay 2 --retry-max-time 120 "$@"; }; \
    mkdir -p /tmp/bin /tmp/dl; \
    fetch -o /tmp/dl/terraform.zip \
      "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_${ARCH}.zip"; \
    echo "${TF_SHA}  /tmp/dl/terraform.zip" | sha256sum -c -; \
    unzip -d /tmp/bin /tmp/dl/terraform.zip terraform; \
    fetch -o /tmp/dl/tflint.zip \
      "https://github.com/terraform-linters/tflint/releases/download/v${TFLINT_VERSION}/tflint_linux_${ARCH}.zip"; \
    echo "${TFL_SHA}  /tmp/dl/tflint.zip" | sha256sum -c -; \
    unzip -d /tmp/bin /tmp/dl/tflint.zip tflint; \
    fetch -o /tmp/bin/sops \
      "https://github.com/getsops/sops/releases/download/v${SOPS_VERSION}/sops-v${SOPS_VERSION}.linux.${ARCH}"; \
    echo "${SOPS_SHA}  /tmp/bin/sops" | sha256sum -c -; \
    chmod 0755 /tmp/bin/sops; \
    /bin/bash /tmp/install_age.sh "${AGE_VERSION}" "${ARCH}" "${AGE_SHA}"

# renovate: datasource=docker depName=ghcr.io/astral-sh/uv
FROM ghcr.io/astral-sh/uv:0.13.9@sha256:d3b601f0c7b118bc1753febf7c41cc80981df678445e0254284eecf84db79a7d AS uv

FROM ${BASE_IMAGE}

ARG BUILD_DATE="unknown"
ARG VCS_REF="unknown"
ARG IMAGE_VENDOR="malpanez"
# renovate: datasource=pypi depName=pre-commit
ARG PRE_COMMIT_VERSION=4.7.0

LABEL org.opencontainers.image.source="https://github.com/malpanez/terraform-cloudflare-github-pages" \
      org.opencontainers.image.description="Terraform devcontainer with TFLint, SOPS, age, and uv-powered pre-commit" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.vendor="${IMAGE_VENDOR}" \
      org.opencontainers.image.created="${BUILD_DATE}" \
      org.opencontainers.image.revision="${VCS_REF}"

ENV DEBIAN_FRONTEND=noninteractive \
    UV_LINK_MODE=copy \
    PRE_COMMIT_VERSION=${PRE_COMMIT_VERSION} \
    TF_PLUGIN_CACHE_DIR=/home/vscode/.terraform.d/plugin-cache \
    WORKSPACE=/workspace \
    DEVCONTAINER_STACK=terraform \
    DEVCONTAINER_TEMPLATE_ROOT=/usr/local/share/devcontainer-skel

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# hadolint ignore=DL3008
RUN apt-get update \
    && apt-get install -y --no-install-recommends bash ca-certificates git openssh-client \
    && apt-get full-upgrade -y \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

COPY --from=uv --link --chmod=0755 /uv /uvx /usr/local/bin/
COPY --from=fetch --link --chmod=0755 /tmp/bin/terraform /tmp/bin/tflint /tmp/bin/sops /tmp/bin/age /tmp/bin/age-keygen /usr/local/bin/

# hadolint ignore=DL3064
ARG USERNAME=vscode
ARG USER_UID=1000
ARG USER_GID=${USER_UID}

RUN groupadd --gid "${USER_GID}" "${USERNAME}" \
    && useradd --uid "${USER_UID}" --gid "${USER_GID}" -m "${USERNAME}" \
    && install -d -o "${USERNAME}" -g "${USERNAME}" "${WORKSPACE}" \
    && install -d -o "${USERNAME}" -g "${USERNAME}" "/home/${USERNAME}/.local/bin" \
    && install -d -o "${USERNAME}" -g "${USERNAME}" "/home/${USERNAME}/.cache/uv" \
    && install -d -o "${USERNAME}" -g "${USERNAME}" "/home/${USERNAME}/.cache/pre-commit" \
    && install -d -o "${USERNAME}" -g "${USERNAME}" "${TF_PLUGIN_CACHE_DIR}" \
    && install -d -m 0755 /usr/local/share/devcontainer-skel/terraform

COPY --chmod=0644 templates/pre-commit/terraform/.pre-commit-config.yaml /usr/local/share/devcontainer-skel/terraform/.pre-commit-config.yaml
COPY --chmod=0755 .devcontainer/scripts/ensure-precommit.sh /usr/local/bin/ensure-precommit

ENV PATH="/home/${USERNAME}/.local/bin:${PATH}"

USER ${USERNAME}

RUN git config --global init.defaultBranch main

WORKDIR ${WORKSPACE}

CMD ["/bin/bash"]
