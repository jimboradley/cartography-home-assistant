ARG BUILD_FROM
FROM ${BUILD_FROM}

USER root

RUN apk add --no-cache jq

COPY run.sh /run.sh
RUN chmod 755 /run.sh

ENTRYPOINT ["/run.sh"]
