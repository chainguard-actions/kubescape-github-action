FROM quay.io/kubescape/kubescape-cli:v3.0.21@sha256:591954e42076059c4b2e4d31988efa2222a397ad9d1569be997985bd88c408ed

# Kubescape uses root privileges for writing the results to a file
USER root

COPY entrypoint.sh /entrypoint.sh

ENTRYPOINT ["/entrypoint.sh"]
