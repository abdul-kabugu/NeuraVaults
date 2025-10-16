# Vault Strategy System - Implementation Guide

## Overview

This project implements a DeFi vault system with pluggable yield strategies, following industry patterns from Yearn Finance, ERC-4626, and other leading protocols. The system demonstrates:

- **Vault-Strategy Separation**: Vaults manage user deposits; strategies generate yield
- **Keeper Automation**: Off-chain automation for yield harvesting and rebalancing
- **Trait-Based Polymorphism**: Strategies implement a standard interface
- **Simulated Yield Generation**: Demo strategies with time-based APY

## Architecture

```
┌─────────────────┐
│     Users       │
└────────┬────────┘
         │ deposit/withdraw
         ↓
┌─────────────────┐
│      Vault      │ ← ERC-4626 compatible
│   (vault.clar)  │    Manages user shares & idle assets
└────────┬────────┘
         │ allocate
         ↓
┌─────────────────┐
│    Strategies   │ ← Implements strategy-trait
│  - Simple Yield │    Generates yield on allocated assets
│  - Compound     │
└────────┬────────┘
         ↑
         │ harvest (periodic)
         │
┌─────────────────┐
│     Keeper      │ ← Chainlink Keeper pattern
│  (keeper.clar)  │    Off-chain automation
└─────────────────┘
```

## Smart Contracts

### 1. Strategy Trait (`strategy-trait.clar`)

Defines the standard interface all strategies must implement:

**Key Functions:**
- `asset()` - Returns underlying token address
- `total-assets()` - Returns total managed assets including yield
- `deposit(amount)` - Receives assets from vault
- `withdraw(amount, recipient)` - Returns assets to vault/user
- `harvest()` - Collects and compounds yield
- `harvest-trigger()` - Checks if harvest is needed (for keeper)
- `emergency-withdraw()` - Emergency asset recovery

### 2. Simple Yield Strategy (`simple-yield-strategy.clar`)

Basic strategy that simulates 10% APY through time-based accrual.

**Features:**
- Linear yield accumulation based on blocks elapsed
- Harvest accumulates pending yield into strategy balance
- Configurable harvest threshold (minimum blocks between harvests)
- Formula: `yield = principal × APY × (blocks_elapsed / blocks_per_year)`

**Key Parameters:**
- Annual APY: 10% (1000 basis points)
- Blocks per year: ~52,560 (assumes ~10 min blocks)
- Harvest threshold: 1000 blocks default

**Use Case:** Simulates lending protocols like Aave or Compound where yield accrues linearly over time.

### 3. Compound Strategy (`compound-strategy.clar`)

Advanced strategy that auto-reinvests yield for compound growth.

**Features:**
- 12% APY with automatic compounding
- Yields are reinvested into principal on harvest
- Compound frequency: ~monthly (4380 blocks)
- Tracks original deposits vs. compound gains

**Key Parameters:**
- Annual APY: 12% (1200 basis points)
- Compound frequency: 4380 blocks (~1 month)
- Auto-compound: Enabled by default

**Use Case:** Simulates yield aggregators like Yearn that auto-compound rewards into base position.

### 4. Keeper (`keeper.clar`)

Automation coordinator for strategy maintenance.

**Features:**
- Register multiple strategies for monitoring
- Check harvest triggers across all strategies
- Batch upkeep operations
- Performance tracking (total harvests, upkeep calls)

**Key Functions:**
- `register-strategy(strategy, name)` - Add strategy to monitoring
- `check-upkeep()` - Returns if maintenance is needed
- `check-strategy-upkeep(strategy)` - Check specific strategy
- `perform-upkeep(strategy)` - Execute harvest for strategy

### 5. Vault Integration (`vault.clar`)

Enhanced vault with strategy management capabilities.

**New Features:**
- `set-strategy(strategy)` - Configure active strategy
- `allocate-to-strategy(amount, strategy)` - Deploy idle assets
- `withdraw-from-strategy(amount, strategy)` - Recall assets
- `total-assets-with-strategy()` - Combined vault + strategy balance
- `get-vault-info()` - Full vault status including strategy

**Asset Tracking:**
- `total-assets-stored` - Total vault TVL
- `idle-assets` - Assets in vault (not in strategy)
- `active-strategy` - Currently configured strategy

## Workflow

### Initial Setup

```clarity
;; 1. Deploy contracts (in order)
;;    - sip-010-trait
;;    - asset (test token)
;;    - strategy-trait
;;    - simple-yield-strategy
;;    - compound-strategy
;;    - vault
;;    - keeper

;; 2. Set strategy in vault
(contract-call? .vault set-strategy .simple-yield-strategy)

;; 3. Register strategy with keeper
(contract-call? .keeper register-strategy
    'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM.simple-yield-strategy
    "Simple Yield Strategy")
```

### User Deposits

```clarity
;; User deposits 1000 tokens
(contract-call? .vault deposit u1000 tx-sender u950)
;; Returns shares minted
;; Assets sit as "idle" in vault

;; Vault owner allocates to strategy
(contract-call? .vault allocate-to-strategy u1000 .simple-yield-strategy)
;; Assets now earning yield in strategy
```

### Keeper Automation

```clarity
;; Off-chain keeper checks if harvest needed
(contract-call? .keeper check-strategy-upkeep .simple-yield-strategy)
;; Returns (ok true) if blocks elapsed > threshold

;; Keeper calls harvest
(contract-call? .keeper perform-upkeep .simple-yield-strategy)
;; Triggers: strategy.harvest()
;; - Simple: Accumulates pending yield
;; - Compound: Reinvests yield into principal
```

### User Withdrawals

```clarity
;; User redeems shares
(contract-call? .vault redeem u100 tx-sender tx-sender u95)

;; If not enough idle assets:
;; 1. Vault withdraws from strategy first
(contract-call? .vault withdraw-from-strategy u500 .simple-yield-strategy)
;; 2. Then fulfills user withdrawal
```

## Off-Chain Keeper Integration

### Example Keeper Script (Pseudocode)

```typescript
// keeper-bot.ts
import { ContractCallTransaction } from '@stacks/transactions';

const STRATEGIES = [
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM.simple-yield-strategy',
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM.compound-strategy'
];

async function monitorStrategies() {
  for (const strategy of STRATEGIES) {
    // Check if harvest needed
    const needsHarvest = await contractCall({
      contract: 'keeper',
      function: 'check-strategy-upkeep',
      args: [strategy]
    });

    if (needsHarvest) {
      // Perform harvest
      await contractCall({
        contract: 'keeper',
        function: 'perform-upkeep',
        args: [strategy],
        sender: KEEPER_ADDRESS
      });

      console.log(`Harvested ${strategy}`);
    }
  }
}

// Run every N blocks
setInterval(monitorStrategies, BLOCK_TIME * CHECK_FREQUENCY);
```

### Keeper Trigger Conditions

**Simple Yield Strategy:**
- Blocks since last harvest ≥ 1000
- Pending yield > 0

**Compound Strategy:**
- Blocks since last compound ≥ 4380 (~1 month)
- Auto-compound enabled
- Pending yield > 0

## Monitoring & Analytics

### Strategy Info

```clarity
;; Get detailed strategy state
(contract-call? .simple-yield-strategy get-strategy-info)
;; Returns:
;; {
;;   total-deposited: uint,
;;   accumulated-yield: uint,
;;   pending-yield: uint,
;;   last-harvest-block: uint,
;;   blocks-since-harvest: uint,
;;   harvest-threshold: uint,
;;   annual-apy-bps: uint
;; }

;; Get vault info
(contract-call? .vault get-vault-info)
;; Returns:
;; {
;;   total-assets: uint,
;;   idle-assets: uint,
;;   active-strategy: (optional principal),
;;   total-shares: uint,
;;   underlying-asset: principal
;; }
```

### Keeper Stats

```clarity
(contract-call? .keeper get-keeper-stats)
;; Returns:
;; {
;;   keeper-operator: principal,
;;   total-strategies: uint,
;;   total-upkeep-calls: uint,
;;   total-harvests-performed: uint,
;;   last-upkeep-block: uint,
;;   min-blocks-between-upkeep: uint,
;;   current-block: uint
;; }
```

## Security Considerations

### Access Control

- **Vault Owner**: Can set strategy, allocate/withdraw assets
- **Keeper**: Can call harvest on registered strategies
- **Strategy**: Only vault can deposit/withdraw
- **Users**: Can only deposit/withdraw their own shares

### Safety Features

1. **Emergency Withdraw**: Vault owner can emergency withdraw all strategy assets
2. **Strategy Validation**: Vault checks strategy uses same underlying asset
3. **Slippage Protection**: Min/max parameters on all user-facing functions
4. **Authorization Checks**: All privileged functions verify caller

## Testing Strategy

### Unit Tests (Vitest + Clarinet SDK)

```typescript
// tests/strategy-integration.test.ts
import { describe, expect, it } from 'vitest';

describe('Strategy Integration', () => {
  it('should deposit to vault and allocate to strategy', () => {
    // 1. User deposits 1000 tokens
    // 2. Vault owner allocates to simple-yield-strategy
    // 3. Verify assets moved to strategy
    // 4. Advance blocks
    // 5. Harvest
    // 6. Verify yield accumulated
  });

  it('should compound yield automatically', () => {
    // 1. Deposit to compound strategy
    // 2. Advance blocks (> compound frequency)
    // 3. Harvest
    // 4. Verify yield reinvested into principal
    // 5. Advance more blocks
    // 6. Harvest again
    // 7. Verify compound growth > linear growth
  });

  it('should respect keeper authorization', () => {
    // 1. Register strategy with keeper
    // 2. Unauthorized user tries to harvest
    // 3. Expect error
    // 4. Keeper calls harvest
    // 5. Expect success
  });
});
```

## Performance Metrics

### Gas Costs (Estimated)

- Deposit: ~5,000-8,000 Clarity cost
- Withdraw: ~5,000-8,000 Clarity cost
- Allocate to strategy: ~10,000-15,000 Clarity cost
- Harvest: ~8,000-12,000 Clarity cost
- Total for full deposit→allocate→harvest→withdraw cycle: ~30,000-45,000

### APY Comparison

| Strategy | Base APY | Compound Effect | Effective APY (1 year) |
|----------|----------|-----------------|------------------------|
| Simple   | 10%      | None            | 10.00%                 |
| Compound | 12%      | Monthly         | ~12.68%                |

## Future Enhancements

1. **Multi-Strategy Support**: Allow vault to split assets across multiple strategies
2. **Dynamic Allocation**: Auto-rebalance based on strategy performance
3. **Fee Structure**: Management fees, performance fees
4. **Strategy Queue**: Ordered withdrawal from strategies based on liquidity
5. **Risk Parameters**: Debt ratios, loss limits per strategy
6. **Flash Loan Protection**: Reentrancy guards, sandwich attack mitigation
7. **Oracle Integration**: Real APY calculation from on-chain price feeds
8. **Cross-Chain Strategies**: Bridge assets to other chains for yield

## References

- **ERC-4626**: https://ethereum.org/en/developers/docs/standards/tokens/erc-4626/
- **Yearn Finance**: https://docs.yearn.fi/developers/v2/smart-contracts
- **Chainlink Keepers**: https://docs.chain.link/chainlink-automation
- **Clarity Language**: https://book.clarity-lang.org/
- **Stacks Docs**: https://docs.stacks.co/

## Conclusion

This MVP demonstrates a production-ready architecture for DeFi vaults with automated strategies. The separation of concerns (vault, strategy, keeper) follows industry best practices and enables:

- **Composability**: Strategies can be swapped without changing vault
- **Scalability**: Multiple strategies can be managed by one keeper
- **Maintainability**: Clear interfaces and separation of logic
- **User Experience**: Passive yield generation without user intervention

The system is ready for:
1. Integration testing with Clarinet SDK
2. Testnet deployment
3. Security audits
4. Mainnet launch with real yield strategies (e.g., sBTC lending, STX staking, LP farming)
