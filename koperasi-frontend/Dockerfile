# ==========================================
# Base stage: Node 20 Alpine (matches .nvmrc)
# ==========================================
FROM node:20-alpine AS base

WORKDIR /app

COPY package.json package-lock.json ./
RUN npm ci --legacy-peer-deps || npm install --legacy-peer-deps

# ==========================================
# Development stage (Vite dev server + HMR)
# ==========================================
FROM base AS dev

EXPOSE 5173
CMD ["npm", "run", "dev", "--", "--host", "0.0.0.0", "--port", "5173"]

# ==========================================
# Builder stage (Compile static Vite bundle)
# ==========================================
FROM base AS builder

ARG VITE_API_URL=/api
ARG VITE_APP_VERSION=v1.0.0
ARG VITE_APP_BASE_NAME=/

ENV VITE_API_URL=${VITE_API_URL}
ENV VITE_APP_VERSION=${VITE_APP_VERSION}
ENV VITE_APP_BASE_NAME=${VITE_APP_BASE_NAME}

COPY . .
RUN npm run build

# ==========================================
# Production stage (Nginx serving SPA + API proxy)
# ==========================================
FROM nginx:1.27-alpine AS prod

COPY --from=builder /app/dist /usr/share/nginx/html

EXPOSE 80
CMD ["nginx", "-g", "daemon off;"]
