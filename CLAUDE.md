# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

This is a Stacks blockchain smart contract project using **Clarinet** for contract development and **Vitest** with the Clarinet SDK for testing. The project develops Clarity smart contracts that run on the Stacks blockchain.

## Development Commands

### Testing
- `npm test` - Run all tests once using Vitest
- `npm run test:report` - Run tests with coverage and cost analysis
- `npm run test:watch` - Watch mode: automatically re-run tests when contracts or test files change

### Clarinet Commands
- `clarinet check` - Validate Clarity contract syntax (also available as VSCode task "check contracts")
- `clarinet console` - Open interactive Clarinet console for manual contract testing
- `clarinet devnet start` - Start local blockchain devnet with configured accounts
- `clarinet devnet stop` - Stop the running devnet

## Architecture

### Smart Contracts
- Clarity contracts are stored in `contracts/` directory with `.clar` extension
- Contract declarations are managed in `Clarinet.toml` under `[contracts.<name>]` sections
- Currently no contracts are enabled (example counter contract is commented out)

### Testing Framework
- Tests use **Vitest** with `vitest-environment-clarinet` for Simnet integration
- Test files go in `tests/` directory with `.ts` extension
- The Simnet provides a fast, in-memory blockchain simulation for testing
- Vitest config (`vitest.config.js`) sets up:
  - Custom Clarinet environment for blockchain simulation
  - Single-threaded execution (required for Clarinet)
  - Custom Clarity matchers (e.g., `expect(...).toBeUint()`)
  - Automatic setup/teardown for simnet initialization

### Network Configuration
- `settings/Devnet.toml` - Local development network with 9 pre-funded accounts (deployer, wallet_1-8, faucet)
- `settings/Testnet.toml` - Stacks testnet configuration
- `settings/Mainnet.toml` - Stacks mainnet configuration
- Each devnet account has 100M STX and 10 sBTC for testing

### Code Quality
- TypeScript with strict mode enabled (`tsconfig.json`)
- Compiler checks for unused locals, parameters, and implicit any types
- Clarinet check-checker analysis enabled for security validation (trusted_sender, trusted_caller, callee_filter all false by default)

## Adding New Contracts

1. Create `.clar` file in `contracts/` directory
2. Add contract entry to `Clarinet.toml`:
   ```toml
   [contracts.contract-name]
   path = "contracts/contract-name.clar"
   epoch = "latest"
   ```
3. Run `clarinet check` to verify syntax
4. Create corresponding test file in `tests/` directory
5. Access contract in tests via the global `simnet` object

## Testing Patterns

Tests have access to:
- `simnet` - Global object for interacting with simulated blockchain
- Custom Clarity matchers for assertions
- Pre-configured accounts from Devnet.toml
- Automatic cost and coverage reporting (with `--costs` and `--coverage` flags)

## Important Notes

- The project uses ESNext modules with bundler module resolution
- Tests must run in single-threaded mode for Clarinet compatibility
- Line endings are enforced as LF (`\n`) via `.vscode/settings.json`
- The `.cache` directory stores Clarinet's compilation cache
- always run Clarinet check after creating a contract to make sure it is valid and fix any resulting errors.
- Follow a TDD workflow, where we first use Clarinet testing SDK to write out failing testes for the desired functionality. Use context7 to read the Hiro docs to see how to use the testing SDK.
- Every time you create a new contract, review it to ensure that it follows these best practices: https://book.clarity-lang.org/ch13-01-coding-style.html   ,https://book.clarity-lang.org/ch13-02-what-to-store-on-chain.html ,https://book.clarity-lang.org/ch13-03-contract-upgradability.html
- Refer to the stacks-network/docs in context7 when writing Clarity code to ensure you are writing the functions, keywords, etc.
- After you finish writing a contract and it has passed its checks, use stacks-network/rendezvous to create a fuzz testing set for it and ensure it passes, Refer to docs using context7 for this.