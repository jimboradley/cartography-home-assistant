ARG BUILD_FROM=ghcr.io/pansalut/koffan:v2.17.0
FROM ${BUILD_FROM}

USER root

RUN apk add --no-cache jq

COPY run.sh /run.sh
RUN chmod 755 /run.sh

ENTRYPOINT ["/run.sh"]
