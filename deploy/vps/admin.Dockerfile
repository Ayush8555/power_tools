# Admin panel (Next.js) for the VPS. Built on the server by deploy/vps/update.sh; replaces Vercel.
# The two NEXT_PUBLIC_ values are public (the API address and the anon key) and are baked into the browser code.
# The service key is given only when the container runs, never at build time.
FROM node:22-alpine
WORKDIR /app
ENV NEXT_TELEMETRY_DISABLED=1
COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY . .
ARG NEXT_PUBLIC_SUPABASE_URL
ARG NEXT_PUBLIC_SUPABASE_ANON_KEY
ENV NEXT_PUBLIC_SUPABASE_URL=$NEXT_PUBLIC_SUPABASE_URL \
    NEXT_PUBLIC_SUPABASE_ANON_KEY=$NEXT_PUBLIC_SUPABASE_ANON_KEY \
    NODE_ENV=production
# dev packages stay: next start needs TypeScript to read next.config.ts
RUN npm run build && rm -rf .next/cache && chown -R node:node .next
USER node
EXPOSE 3000
CMD ["npx", "next", "start", "-H", "0.0.0.0", "-p", "3000"]
