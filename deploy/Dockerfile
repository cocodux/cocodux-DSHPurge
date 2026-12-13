# DeepSeek Harness with the system monitor and the workspace porter, on Linux.
#
#   docker build -f deploy/Dockerfile -t dsh-bundles:1.0.0 .
#   docker run -d --name dsh -p 3080:3080 -v dsh-home:/dsh-home dsh-bundles:1.0.0
#
# The image carries the bundles and the installer, never a credential: model
# providers are configured in the running instance (Settings -> Models) or
# through environment variables you pass at run time.
FROM node:22-bookworm-slim

ARG DSH_VERSION=0.2.2-rc.3
ARG PNPM_VERSION=10.18.3

ENV DEBIAN_FRONTEND=noninteractive \
    DSH_HOME=/dsh-home \
    DSH_PROFILE=web \
    DSH_BUNDLES_DIR=/opt/cocodux-DSHPurge \
    NODE_ENV=production

# tar and zstd are what the porter engine and the session logs need; ca-certificates
# is what every outbound HTTPS call needs.
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates tar gzip zstd tini \
 && rm -rf /var/lib/apt/lists/*

RUN npm install --global "@deepseek-ai/dsh@${DSH_VERSION}" "pnpm@${PNPM_VERSION}" \
 && npm cache clean --force

COPY . /opt/cocodux-DSHPurge
RUN chmod +x /opt/cocodux-DSHPurge/deploy/docker-entrypoint.sh \
 && mkdir -p "$DSH_HOME" \
 && node --check /opt/cocodux-DSHPurge/plugins-src/dsh-system-monitor/index.js \
 && node --check /opt/cocodux-DSHPurge/plugins-src/dsh-workspace-porter/index.js \
 && node --check /opt/cocodux-DSHPurge/plugins-src/dsh-workspace-porter/engine.js

VOLUME ["/dsh-home"]
EXPOSE 3080

# The web app binds a concrete address, never a wildcard, so the entrypoint
# records the one it chose and the probe reads it back.
HEALTHCHECK --interval=30s --timeout=5s --start-period=40s --retries=3 \
  CMD node -e "const fs=require('node:fs');const h=fs.readFileSync('/tmp/dsh-host','utf8').trim();fetch('http://'+h+':'+(process.env.DSH_PORT||3080)+'/').then(r=>process.exit(r.status<500?0:1)).catch(()=>process.exit(1))"

ENTRYPOINT ["/usr/bin/tini", "--", "/opt/cocodux-DSHPurge/deploy/docker-entrypoint.sh"]
