up:
	./run-docker.sh

down:
	docker compose down

logs:
	docker compose logs -f web auth bank

status:
	docker compose ps

reset:
	docker compose down -v

rebuild:
	docker compose up --build -d
