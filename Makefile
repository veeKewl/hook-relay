.PHONY: setup dev stop logs test lint migrate

setup:
	[ -f .env ] || cp .env.example .env
	cd frontend && pnpm install
	cd backend && bundle install
	docker compose build

dev:
	docker compose up

stop:
	docker compose down

logs:
	docker compose logs -f

test:
	cd frontend && pnpm test && pnpm test:e2e
	cd backend && bundle exec rspec

lint:
	cd frontend && pnpm lint && pnpm format:check
	cd backend && bundle exec rubocop && bundle exec brakeman -q

migrate:
	docker compose run --rm backend bin/rails db:prepare
