FROM node:24.24.0-trixie-slim AS build
WORKDIR /app
ENV NEXT_TELEMETRY_DISABLED=1
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
RUN npm run build

FROM node:24.24.0-trixie-slim
# HOSTNAME: listen on every address, because "localhost" inside a container is unreachable
# from outside it.
ENV NODE_ENV=production NEXT_TELEMETRY_DISABLED=1 HOSTNAME=0.0.0.0 PORT=3000
WORKDIR /app

# npm isn't used at runtime. Removing it also removes its vulnerabilities from scans.
RUN rm -rf /usr/local/lib/node_modules /usr/local/bin/npm /usr/local/bin/npx /opt/yarn*

COPY --from=build /app/.next/standalone ./
COPY --from=build /app/.next/static ./.next/static

# The "node" user, as a number: Kubernetes' runAsNonRoot check can't verify a name.
USER 1000
CMD ["node", "server.js"]
