.PHONY: check lint fix typecheck

check: lint typecheck

node_modules: package.json
	npm install
	touch node_modules

lint: node_modules
	npm run lint

fix: node_modules
	npm run format

typecheck: node_modules
	npm run typecheck

clean:
	rm -rf node_modules
