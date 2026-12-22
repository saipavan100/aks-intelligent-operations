FROM node:24-alpine AS build
WORKDIR /src
COPY package*.json ./
RUN if [ -f package-lock.json ]; then npm ci; else npm install; fi
COPY index.html main.tsx style.css ./
RUN npm run build
FROM nginxinc/nginx-unprivileged:alpine
COPY --from=build /src/dist/ /usr/share/nginx/html/
COPY default.conf /etc/nginx/conf.d/default.conf
