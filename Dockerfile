FROM node:22-slim

WORKDIR /app
COPY package.json server.mjs ./

# Mount your host ~/.gemini and ~/.agy-assist-bridge.json plus agy CLI binary
ENV AGY_BRIDGE_HOST=0.0.0.0
ENV AGY_BRIDGE_PORT=8766
ENV AGY_BRIDGE_BACKEND=cli

EXPOSE 8766
CMD ["node", "server.mjs"]
