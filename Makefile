.PHONY: build test test-fork fmt lint clean economics

build:
	forge build

test:
	forge test --no-match-path 'test/fork/*'

test-fork:
	forge test --match-path 'test/fork/UniswapV3Migration.t.sol' -vv

test-fork-testnet:
	BSC_RPC_URL=bsc_testnet FORK_BLOCK=0 forge test --match-path 'test/fork/UniswapV3Migration.t.sol' -vv

fmt:
	forge fmt

fmt-check:
	forge fmt --check

clean:
	forge clean

economics:
	forge script script/ComputeEconomics.s.sol:ComputeEconomics -vv

coverage:
	forge coverage --report summary

snapshot:
	forge snapshot

export-abi: build
	bash scripts/export-abi.sh

ci: fmt-check build test export-abi
