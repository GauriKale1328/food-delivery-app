# ---- build Flutter web ----
FROM ghcr.io/cirruslabs/flutter:stable AS build
WORKDIR /work
# generate a clean Flutter scaffold (adds web/ folder), then drop in our code
RUN flutter create --platforms web --project-name food_delivery app
WORKDIR /work/app
COPY pubspec.yaml ./pubspec.yaml
COPY lib/ ./lib/
RUN rm -rf test && flutter pub get && flutter build web --release

# ---- serve with Nginx ----
FROM nginx:alpine
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /work/app/build/web /usr/share/nginx/html
EXPOSE 80
