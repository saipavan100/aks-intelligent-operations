FROM node:24-alpine
WORKDIR /app
COPY package*.json ./
RUN npm ci --ignore-scripts --omit=dev
COPY server.mjs start.mjs ./
USER node
CMD ["node","start.mjs"]
