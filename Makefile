.PHONY: setup dev stop logs test lint lint-frontend lint-backend rubocop migrate

setup:
	[ -f .env ] || cp .env.example .env
	cd frontend && pnpm install
	cd backend && bundle config set --local path .bundle/gems && bundle install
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

lint: lint-frontend lint-backend

lint-frontend:
	cd frontend && pnpm lint && pnpm format:check

lint-backend: rubocop
	cd backend && bundle exec brakeman -q

rubocop:
	cd backend && bundle exec rubocop

migrate:
	docker compose run --rm backend bin/rails db:prepare
