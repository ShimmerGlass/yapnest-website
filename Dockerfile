# The official nginx image, run as its `nginx` user (uid 101) on 8080: the container needs no root and no
# capabilities, and the site is static so nothing else is asked of it. The proxy in front publishes it.
# nginxinc/nginx-unprivileged stopped publishing at 1.30.6, without 1.30.7's and 1.30.8's security fixes.
# 1.30.8-alpine, pinned by digest like the other images.
FROM nginx:1.30.9-alpine@sha256:f4d899d80aace5e118306956588eb256be0a1bcac97058d98e4788cd1c9082d5 AS base


# The checks run as part of the build, so a failing check fails the image, and CI needs nothing but Docker. The
# stage brings its own node and nginx: the HTML validator, the link check, `nginx -t`, and a real nginx
# queried with curl. It is built on the image's own nginx, so the config is tested on the version it ships with.
FROM base AS test

USER root
RUN apk add --no-cache nodejs npm curl
WORKDIR /check
RUN npm install --no-audit --no-fund --no-save html-validate@11.16.2

COPY nginx.conf /etc/nginx/nginx.conf
COPY public /srv/site
COPY .htmlvalidate.json ./
COPY tests tests
RUN npx html-validate --config .htmlvalidate.json /srv/site \
    && node tests/links.mjs /srv/site \
    && nginx -t \
    && tests/smoke.sh \
    && touch /tested


FROM base

USER nginx
COPY nginx.conf /etc/nginx/nginx.conf
COPY public /srv/site
# Nothing is copied from the test stage but its verdict: this fails the build if the stage did not pass.
RUN --mount=type=bind,from=test,source=/tested,target=/tested true

EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s CMD wget -q -O /dev/null http://127.0.0.1:8080/healthz || exit 1
