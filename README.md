# Tokenized Vault System for Stacks Blockchain

A fully SIP-010 compliant tokenized vault smart contract implementing ERC-4626 style vault functionality on the Stacks blockchain using Clarity.

## Overview

This project implements a **tokenized vault** system that accepts deposits of SIP-010 fungible tokens (like sBTC) and issues vault shares in return. The vault follows the principles of Ethereum's ERC-4626 (Tokenized Vault Standard), adapted for the Clarity programming language and Stacks blockchain.

## Features

### SIP-010 Compliance
- Fully implements the SIP-010 Fungible Token Standard for vault shares
- Standard functions: `transfer`, `get-balance`, `get-total-supply`, `get-name`, `get-symbol`, `get-decimals`, `get-token-uri`

### ERC-4626 Vault Functions
The vault implements all core ERC-4626 functions:

**Core Functions:**
- `deposit` - Deposit assets and receive shares
- `mint` - Mint exact amount of shares by depositing assets
- `withdraw` - Withdraw exact amount of assets by burning shares
- `redeem` - Burn exact amount of shares to receive assets

**Query Functions:**
- `total-assets` - Total amount of underlying assets held by the vault
- `convert-to-shares` - Calculate shares for a given amount of assets
- `convert-to-assets` - Calculate assets for a given number of shares
- `preview-deposit`, `preview-mint`, `preview-withdraw`, `preview-redeem` - Preview operations without executing

**Max Functions:**
- `max-deposit`, `max-mint`, `max-withdraw`, `max-redeem` - Query maximum amounts for each operation

### Additional Features
- **Slippage Protection**: All deposit/withdraw operations support minimum/maximum amount parameters
- **Allowance System**: Supports delegated withdrawals via `approve` and `allowance` functions
- **Safe Math**: All conversions handle rounding correctly to prevent dust issues

## Contract Architecture

### Contracts

1. **`sip-010-trait.clar`**
   - Defines the SIP-010 fungible token trait interface
   - Used by both the asset and vault contracts

2. **`asset.clar`**
   - Mock SIP-010 token for testing purposes
   - Represents the underlying asset (e.g., sBTC, STX)
   - Pre-mints tokens to test accounts for development

3. **`vault.clar`**
   - Main vault contract implementing SIP-010 and ERC-4626 functionality
   - Manages deposits, withdrawals, and share accounting
   - Maintains 1:1 initial ratio between assets and shares

4. **`vault-fuzz.clar`**
   - Fuzz testing contract with property-based tests and invariants
   - Compatible with Rendezvous fuzzer for comprehensive testing

## Installation

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity smart contract development tool
- Node.js >= 18
- npm or yarn

### Setup

```bash
# Clone the repository
git clone <repository-url>
cd super-vaults

# Install dependencies
npm install

# Validate contracts
clarinet check

# Run tests
npm test
```

## Testing

### Unit Tests
The project includes comprehensive unit tests using Vitest and the Clarinet SDK:

```bash
# Run all tests
npm test

# Run tests with coverage
npm run test:report

# Watch mode for development
npm run test:watch
```

**Test Coverage:**
- ✅ 35 passing tests
- SIP-010 compliance tests
- Deposit and mint functionality
- Withdraw and redeem functionality
- Conversion function accuracy
- Preview function correctness
- Max function bounds
- Integration tests for full deposit/withdraw cycles

### Fuzz Testing

The vault includes property-based tests and invariants for fuzz testing with Rendezvous:

**Property Tests:**
- Deposit-withdraw roundtrip preserves value
- Mint-redeem roundtrip preserves value
- Conversion functions are inverse operations
- Multiple equal deposits result in equal shares

**Invariants:**
- Total shares backed by assets
- Assets sufficient for withdrawals
- Share value maintained (non-decreasing)
- Conversion symmetry
- Total supply consistency

To run fuzz tests:
```bash
# Install Rendezvous
npm install @stacks/rendezvous

# Run fuzzer (if configured)
npx rendezvous contracts/vault-fuzz.clar
```

## Usage Examples

### Depositing Assets

```clarity
;; Deposit 1000 assets and receive shares
;; Requires minimum 950 shares (5% slippage tolerance)
(contract-call? .vault deposit u1000 tx-sender u950)
```

### Minting Shares

```clarity
;; Mint exactly 1000 shares
;; Willing to deposit maximum 1100 assets (10% slippage tolerance)
(contract-call? .vault mint u1000 tx-sender u1100)
```

### Withdrawing Assets

```clarity
;; Withdraw exactly 500 assets
;; Willing to burn maximum 550 shares (10% slippage tolerance)
(contract-call? .vault withdraw u500 tx-sender tx-sender u550)
```

### Redeeming Shares

```clarity
;; Redeem 500 shares for assets
;; Expecting minimum 450 assets (10% slippage tolerance)
(contract-call? .vault redeem u500 tx-sender tx-sender u450)
```

### Query Functions

```clarity
;; Get total assets in vault
(contract-call? .vault total-assets)

;; Convert 1000 assets to shares
(contract-call? .vault convert-to-shares u1000)

;; Preview deposit outcome
(contract-call? .vault preview-deposit u1000)

;; Check vault share balance
(contract-call? .vault get-balance 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

## Best Practices

The contracts follow Clarity best practices as outlined in the [Clarity Book](https://book.clarity-lang.org/):

1. **Clear error constants** - All error conditions have descriptive constants
2. **Read-only functions** - Queries use `define-read-only` for gas efficiency
3. **Minimal on-chain storage** - Only essential data is stored on-chain
4. **Proper let bindings** - Variables are defined cleanly without nested lets
5. **Safe math operations** - All arithmetic includes overflow checks
6. **Access control** - Proper authorization checks for privileged operations

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u101 | err-not-authorized | Caller is not authorized for this operation |
| u102 | err-zero-amount | Operation attempted with zero amount |
| u103 | err-insufficient-balance | Insufficient balance for operation |
| u104 | err-slippage | Slippage tolerance exceeded |
| u105 | err-transfer-failed | Asset transfer failed |
| u106 | err-division-by-zero | Division by zero attempted |

## Security Considerations

1. **Slippage Protection**: Always use appropriate min/max parameters to protect against front-running
2. **Rounding**: The vault rounds in favor of the vault to prevent share value erosion
3. **Zero Amounts**: All operations reject zero amounts to prevent dust attacks
4. **Authorization**: Withdrawals on behalf of others require proper allowance
5. **Asset Contract**: The underlying asset contract is set at deployment and cannot be changed

## Development

### Project Structure

```
super-vaults/
├── contracts/
│   ├── sip-010-trait.clar    # SIP-010 trait definition
│   ├── asset.clar             # Test asset token
│   ├── vault.clar             # Main vault contract
│   └── vault-fuzz.clar        # Fuzz tests
├── tests/
│   └── vault.test.ts          # Unit tests
├── settings/
│   ├── Devnet.toml            # Local devnet configuration
│   ├── Testnet.toml           # Testnet configuration
│   └── Mainnet.toml           # Mainnet configuration
├── Clarinet.toml              # Project configuration
├── vitest.config.js           # Test configuration
└── package.json               # Node dependencies
```

### Adding New Functionality

To extend the vault:

1. Add new functions to `contracts/vault.clar`
2. Write tests in `tests/vault.test.ts`
3. Run `clarinet check` to validate syntax
4. Run `npm test` to verify functionality
5. Add property tests to `vault-fuzz.clar` if applicable

## Deployment

### Local Devnet

```bash
# Start local devnet
clarinet devnet start

# Deploy contracts (automatic in devnet)
```

### Testnet/Mainnet

1. Update contract references in deployment configuration
2. Replace `.asset` with actual SIP-010 token contract address
3. Deploy contracts using Clarinet or Hiro Platform
4. Verify deployment on explorer

```bash
# Deploy to testnet
clarinet deploy --testnet

# Deploy to mainnet
clarinet deploy --mainnet
```

## Future Enhancements

Potential improvements for production use:

1. **Fee Mechanism**: Add performance fees and management fees
2. **Strategy Pattern**: Support multiple investment strategies
3. **Upgradability**: Implement proxy pattern for contract upgrades
4. **Multi-Asset**: Support multiple underlying assets
5. **Yield Optimization**: Integrate with DeFi protocols for yield generation
6. **Emergency Pause**: Add circuit breaker for emergency situations

## License

MIT

## Contributing

Contributions are welcome! Please:

1. Fork the repository
2. Create a feature branch
3. Add tests for new functionality
4. Ensure all tests pass
5. Submit a pull request

## Resources

- [Stacks Documentation](https://docs.stacks.co/)
- [Clarity Language Book](https://book.clarity-lang.org/)
- [SIP-010 Specification](https://github.com/stacksgov/sips/blob/main/sips/sip-010/sip-010-fungible-token-standard.md)
- [ERC-4626 Specification](https://eips.ethereum.org/EIPS/eip-4626)
- [Clarinet Documentation](https://docs.hiro.so/clarinet)

## Support

For questions or issues:
- Open an issue on GitHub
- Join the Stacks Discord
- Check the Clarity documentation

---

**Built with ❤️ for the Stacks ecosystem**
