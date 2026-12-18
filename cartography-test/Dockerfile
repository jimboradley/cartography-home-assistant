ARG CARTOGRAPHY_REPO=https://github.com/jimboradley/Cartography.git
ARG CARTOGRAPHY_REF=2824b8d4a77d2571d1c3d978d7223312dea616ec
ARG CARTOGRAPHY_HA_REPO=https://github.com/jimboradley/cartography-home-assistant.git
ARG CARTOGRAPHY_HA_REF=47557dfbbf5c9e10da90ea993b1a1cf3413ed061

FROM alpine:3.23 AS source
ARG CARTOGRAPHY_REPO
ARG CARTOGRAPHY_REF
ARG CARTOGRAPHY_HA_REPO
ARG CARTOGRAPHY_HA_REF
RUN apk add --no-cache git python3 py3-pillow \
    && mkdir /src \
    && git -C /src init \
    && git -C /src remote add origin "${CARTOGRAPHY_REPO}" \
    && git -C /src fetch --depth 1 origin "${CARTOGRAPHY_REF}" \
    && git -C /src checkout --detach FETCH_HEAD \
    && git -C /src rev-parse HEAD > /src/.cartography-commit \
    && rm -rf /src/.git \
    && mkdir /cartography-home-assistant \
    && git -C /cartography-home-assistant init \
    && git -C /cartography-home-assistant remote add origin "${CARTOGRAPHY_HA_REPO}" \
    && git -C /cartography-home-assistant fetch --depth 1 origin "${CARTOGRAPHY_HA_REF}" \
    && git -C /cartography-home-assistant checkout --detach FETCH_HEAD \
    && cp -r /cartography-home-assistant/cartography/branding /branding \
    && python3 /cartography-home-assistant/cartography/branding/apply-branding.py /src \
    && rm -rf /cartography-home-assistant

FROM node:22-alpine AS css
WORKDIR /app
COPY --from=source /src/package.json /src/package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY --from=source /src/ ./
RUN npm run build:css

FROM golang:1.26.6-alpine3.23 AS builder
WORKDIR /app
RUN apk add --no-cache gcc musl-dev
COPY --from=source /src/go.mod /src/go.sum ./
RUN go mod download
COPY --from=source /src/ ./
COPY --from=css /app/static/app.css ./static/app.css
RUN --mount=type=cache,id=cartography-test-go-build,target=/root/.cache/go-build \
    VERSION=$(cat VERSION | tr -d '\\n') && \
    GIT_COMMIT=$(cat .cartography-commit) && \
    CGO_ENABLED=1 go build -ldflags "-X shopping-list/handlers.AppVersion=${VERSION} -X shopping-list/handlers.GitCommit=${GIT_COMMIT}" -o shopping-list .

FROM alpine:3.23
LABEL org.opencontainers.image.source="https://github.com/jimboradley/Cartography"
LABEL org.opencontainers.image.description="Temporary Cartography test image"
WORKDIR /app
RUN apk upgrade --no-cache && \
    apk add --no-cache ca-certificates tzdata jq && \
    mkdir -p /data
COPY --from=builder /app/shopping-list /app/shopping-list
COPY run.sh /run.sh
RUN chmod 755 /run.sh
ENV APP_ENV=production
ENV PORT=8080
ENV DB_PATH=/data/shopping.db
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD wget --no-verbose --tries=1 --spider "http://127.0.0.1:${PORT}/health" || exit 1
ENTRYPOINT ["/run.sh"]
