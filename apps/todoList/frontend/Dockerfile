FROM node:26.13.1-alpine AS build

WORKDIR /app

COPY package*.json ./

RUN npm ci

COPY . .

RUN npm run build


FROM nginx:1.31.10 AS final

COPY nginx.conf /etc/nginx/conf.d/default.conf

COPY --from=build /app/dist/todo-list/browser/ /usr/share/nginx/html/