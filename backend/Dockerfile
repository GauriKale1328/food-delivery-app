# ---- build stage ----
FROM golang:1.22-alpine AS build
WORKDIR /src
COPY go.mod main.go ./
RUN go mod tidy && CGO_ENABLED=0 go build -o /backend .

# ---- runtime stage ----
FROM alpine:3.20
COPY --from=build /backend /backend
EXPOSE 8080
CMD ["/backend"]
