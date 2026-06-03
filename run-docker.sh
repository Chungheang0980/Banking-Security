#!/usr/bin/env sh
set -eu

docker compose up --build -d

echo ""
echo "BG Bank is running:"
echo "  Web app:         http://127.0.0.1:5001"
echo "  Backend monitor: http://127.0.0.1:5001/backend"
echo ""
echo "Useful commands:"
echo "  docker compose logs -f web auth bank"
echo "  docker compose down"
echo "  docker compose down -v   # reset demo data"
