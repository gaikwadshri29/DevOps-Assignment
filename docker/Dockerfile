FROM node:20-alpine AS base

WORKDIR /app
COPY app/package.json ./
RUN npm install --omit=dev
COPY app/server.js ./

ENV NODE_ENV=production
ENV PORT=8080
EXPOSE 8080

USER node
CMD ["node", "server.js"]
