FROM alpine:3.22 AS source

RUN apk add --no-cache git

ARG ADR_VERSION=1.4

RUN git clone --depth 1 --branch "${ADR_VERSION}" https://github.com/doublespeakgames/adarkroom.git /src \
    && rm -rf /src/.git

FROM nginx:1.31.10

COPY --from=source /src/ /usr/share/nginx/html/