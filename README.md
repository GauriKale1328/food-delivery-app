# Food Delivery App – Docker Multi-Container (Case Study 7)

| Component | Tech | Notes |
|-----------|------|-------|
| Frontend  | Flutter web + Nginx | port 8080, proxies `/api/` to backend |
| Backend   | Go (3 replicas)     | port 8080 internal only |
| Database  | MongoDB 7           | named volume `mongo_data` |

## Run (GitHub Codespaces or Play with Docker)
```bash
docker compose up -d --build
docker compose ps                      # shows 3 backend containers
```
Open port **8080** (Codespaces: Ports tab -> open in browser).

## Demonstrations
**1. All containers running + 3 replicas**
```bash
docker compose ps
docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Image}}"
```
**2. Load balancing across replicas** (watch `served_by` change)
```bash
for i in 1 2 3 4 5 6; do curl -s localhost:8080/api/health; echo; done
```
**3. Backend -> MongoDB communication** (hostname `mongodb`, not localhost)
```bash
docker compose logs backend | grep "connected to MongoDB"
docker compose exec backend env | grep MONGO_URI
```
**4. Save an order + verify in DB**
```bash
curl -X POST localhost:8080/api/orders -H "Content-Type: application/json" \
  -d '{"customer_name":"Asha","item":"Pizza","quantity":2,"address":"Pune"}'
docker compose exec mongodb mongosh fooddelivery --eval "db.orders.find().pretty()"
```
**5. Persistence: remove and recreate containers**
```bash
docker compose down            # removes containers + network, KEEPS volume
docker volume ls               # mongo_data (project-prefixed) still exists
docker compose up -d
curl localhost:8080/api/orders # old orders still there
```
(`docker compose down -v` would delete the volume.)

## Scale to a different number
```bash
docker compose up -d --scale backend=5
```
