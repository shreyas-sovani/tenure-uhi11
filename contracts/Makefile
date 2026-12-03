# Tenure contracts — run from contracts/ (or `make -C contracts <target>` from the repo root)
SHELL := /bin/bash
export PATH := $(HOME)/.foundry/bin:$(PATH)
RPC_LOCAL ?= http://127.0.0.1:8545
# anvil default account #0 (public test key, never a real key)
ANVIL_KEY ?= 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80

.PHONY: build test test-deep snapshot snapshot-check sizes local export-abi deploy-sepolia verify e2e e2e-fees ci rename fmt fmt-check

build:
	forge build

fmt:
	forge fmt

fmt-check:
	forge fmt --check

sizes:
	forge build --sizes | grep -E "^\| (Contract|Tenure|VolBand|Mock|Reshape|Ledger|Strategy|Shadow|Scoring|League|Ladder|Fee|Intent|Benchmark)" || true
	@bash scripts/check-sizes.sh

test:
	FOUNDRY_PROFILE=ci forge test --no-match-path 'test/replay/*'

test-deep:
	FOUNDRY_PROFILE=deep forge test --no-match-path 'test/replay/*'

snapshot:
	FOUNDRY_PROFILE=ci forge snapshot --no-match-path 'test/replay/*' --nmt '^invariant_'

snapshot-check:
	FOUNDRY_PROFILE=ci forge snapshot --check --tolerance 5 --no-match-path 'test/replay/*' --nmt '^invariant_'

export-abi:
	bash scripts/export-abi.sh

# Deploys the full local stack against a running anvil and writes ../deployments/local.json
local:
	forge script script/LocalDemo.s.sol:LocalDemo --rpc-url $(RPC_LOCAL) --private-key $(ANVIL_KEY) --broadcast --slow
	bash scripts/export-abi.sh

# Real key is read from the environment only (`priv_key` in ../.env); never printed.
# Target chain is Ethereum Sepolia (11155111). Addresses: ../deployments/ethereum-sepolia.json.
deploy-sepolia:
	bash scripts/deploy-sepolia.sh

verify:
	bash scripts/verify.sh

e2e:
	bash scripts/e2e.sh

# Fee and gain half of A5.2. The fast pool from e2e.sh is already live.
e2e-fees:
	bash scripts/e2e-fees.sh

replay:
	FOUNDRY_PROFILE=replay forge test --match-path test/replay/Replay.t.sol

ci: fmt-check sizes test

rename:
	@test -n "$(NAME)" || (echo "usage: make rename NAME=Foo" && exit 1)
	sed -i.bak 's|string constant PROJECT_NAME = ".*";|string constant PROJECT_NAME = "$(NAME)";|' src/Constants.sol && rm -f src/Constants.sol.bak
	grep -rl --include='*.sol' '@title' src script | xargs sed -i.bak 's|@title Tenure|@title $(NAME)|' ; find src script -name '*.bak' -delete
