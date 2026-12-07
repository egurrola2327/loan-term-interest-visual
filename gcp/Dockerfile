# Build from the repo root: docker build -f gcp/Dockerfile .
FROM node:24-slim
WORKDIR /app
COPY server.js package.json loan_dataset.csv ./
COPY public ./public
USER node
CMD ["node", "server.js"]
