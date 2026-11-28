# Stage 1: Build Stage
FROM node:22-alpine AS builder
WORKDIR /app

# Copy package manifests first for layer caching
COPY package*.json ./
RUN npm ci --legacy-peer-deps

# Copy source code and build production assets
COPY . .
RUN npm run build

# Stage 2: Slim Non-Root Runtime Stage
FROM nginx:1.27-alpine AS runtime

# Create non-root group and user
RUN addgroup -S appgroup && adduser -S appuser -G appgroup

# Copy custom non-root Nginx config and ONLY the built artifacts from Stage 1
COPY nginx.conf /etc/nginx/nginx.conf
COPY --from=builder /app/dist /usr/share/nginx/html

# Set ownership for non-root execution
RUN chown -R appuser:appgroup /usr/share/nginx/html /etc/nginx/nginx.conf

# Switch to non-root user
USER appuser

# Expose only the application port
EXPOSE 8081

# Health check verifying Nginx serves the app
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -qO- http://127.0.0.1:8081/ || exit 1

CMD ["nginx", "-g", "daemon off;"]
