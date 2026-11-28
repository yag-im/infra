FROM mcr.microsoft.com/devcontainers/python:3-3.14-trixie

ARG DEBIAN_FRONTEND=noninteractive

# openjdk-21-jre (Java 17+) is required for systemticks.c4-dsl-extension
RUN apt-get update \
    && apt-get install --no-install-recommends -y \
        openjdk-21-jre \
        jq \
        vim \
        wget \
        unzip \
    && apt-get clean -y \
    && rm -rf /var/lib/apt/lists/* /var/cache/apt/*

# packer is for OVH images building
ARG PACKER_VERSION=1.16.1
RUN curl -fsSLO https://releases.hashicorp.com/packer/${PACKER_VERSION}/packer_${PACKER_VERSION}_linux_amd64.zip \
    && unzip packer_${PACKER_VERSION}_linux_amd64.zip \
    && install -m 0755 packer /usr/local/bin/packer \
    && rm -f packer packer_${PACKER_VERSION}_linux_amd64.zip

RUN pip install --upgrade pip

# ansible
RUN python3 -m pip install ansible

# nodejs install (required by aws-cdk)
ENV NVM_DIR=/usr/local/share/nvm
ENV NODE_VERSION=stable
RUN curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.41.0/install.sh | bash
RUN echo "source $NVM_DIR/nvm.sh && \
    nvm install $NODE_VERSION && \
    nvm alias default $NODE_VERSION && \
    nvm use default" | bash
ENV NODE_PATH=$NVM_DIR/v$NODE_VERSION/lib/node_modules
ENV PATH=$NVM_DIR/versions/node/v$NODE_VERSION/bin:$PATH

# aws-cdk
RUN npm install -g aws-cdk

# Cloud deployments deps

## OVH
RUN python3 -m pip install python-openstackclient

## opentofu
ENV OPENTOFU_VERSION=1.13.10
RUN wget https://github.com/opentofu/opentofu/releases/download/v${OPENTOFU_VERSION}/tofu_${OPENTOFU_VERSION}_amd64.deb \
    && dpkg -i tofu_${OPENTOFU_VERSION}_amd64.deb

## kubectl
RUN curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl" \
    && install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl

## helm
RUN curl -fsSL -o get_helm.sh https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 \
    && chmod 700 get_helm.sh \
    && ./get_helm.sh
