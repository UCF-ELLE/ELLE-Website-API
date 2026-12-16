# ELLE website (Next.js, basePath /elle). Build context: the repository root.
# The browser calls the API at /elleapi on the same site (Apache sends that
# to elle-api), so the build needs no API address.

FROM docker.io/library/node:24.22.3-trixie-slim AS build
WORKDIR /src
COPY templates/package.json templates/package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY templates ./
RUN NEXT_TELEMETRY_DISABLED=1 npm run build \
 && npm prune --omit=dev --no-audit --no-fund

FROM docker.io/library/node:24.22.3-trixie-slim
ENV NODE_ENV=production \
    NEXT_TELEMETRY_DISABLED=1
WORKDIR /app
COPY --from=build --chown=node:node /src/package.json /src/next.config.js ./
COPY --from=build --chown=node:node /src/node_modules node_modules
COPY --from=build --chown=node:node /src/.next .next
COPY --from=build --chown=node:node /src/public public
# The Unity game builds and the tutorial videos are not in git. The quadlet
# mounts them from ~/elle-files over public/games and public/static/videos.
USER node
EXPOSE 3001
CMD ["node_modules/.bin/next", "start", "-p", "3001", "-H", "0.0.0.0"]
