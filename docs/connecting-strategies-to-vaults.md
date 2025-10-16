# Connecting Strategies to Vaults

## Overview

This guide explains how to connect yield-generating strategies to vaults in the Super Vaults system. Vaults act as the main user-facing contracts that accept deposits, while strategies are specialized contracts that actively deploy those assets to generate yield.

## Architecture

The system uses a modular architecture where:

- **Vaults** - ERC-4626 compliant contracts that hold user deposits and mint shares
- **Strategies** - Contracts that implement investment logic to generate yield
- **Strategy Trait** - Standard interface that all strategies must implement
- **Keeper** - Off-chain automation that triggers strategy harvests

```
┌─────────────┐
│    Users    │
└──────┬──────┘
       │ deposit/withdraw
       ▼
┌─────────────────┐
│   sBTC Vault    │  (ERC-4626 compliant)
│  - Mint shares  │
│  - Track assets │
└────────┬────────┘
         │ allocate/withdraw
         ▼
┌──────────────────┐
│   Strategy       │  (Implements strategy-trait)
│ - Deploy assets  │
│ - Generate yield │
│ - Auto-compound  │
└──────────────────┘
         ▲
         │ harvest (automated)
┌────────┴────────┐
│     Keeper      │
└─────────────────┘
```

## Strategy Trait Interface

All strategies must implement the following trait (defined in `contracts/strategy-trait.clar`):

```clarity
(define-trait strategy-trait
    (
        ;; Returns the address of the underlying asset
        (asset () (response principal uint))

        ;; Returns total assets held by strategy
        (total-assets () (response uint uint))

        ;; Deposit assets from vault
        (deposit (uint) (response bool uint))

        ;; Withdraw assets back to vault
        (withdraw (uint principal) (response uint uint))

        ;; Harvest yields and report gains
        (harvest () (response uint uint))

        ;; Check if harvest is needed
        (harvest-trigger () (response bool uint))

        ;; Get vault address
        (vault () (response principal uint))

        ;; Get keeper address
        (keeper () (response principal uint))

        ;; Emergency withdraw all assets
        (emergency-withdraw () (response uint uint))
    )
)
```

## Example: Connecting Simple Yield Strategy to sBTC Vault

### Step 1: Deploy the Strategy Contract

The `simple-yield-strategy.clar` contract simulates yield generation with a 10% APY. Deploy this contract first:

```bash
clarinet deployments apply --network devnet
```

### Step 2: Set the Strategy on the Vault

Only the vault owner can set the active strategy. The vault verifies that the strategy uses the same underlying asset (sBTC).

**Contract Call:**

```clarity
;; Set the simple-yield-strategy as the active strategy
(contract-call? .sbtc-vault set-strategy .simple-yield-strategy)
```

**What happens:**
- Vault verifies strategy implements the strategy-trait
- Vault checks that strategy's `asset()` matches vault's SBTC-TOKEN
- Vault stores strategy principal in `active-strategy` variable
- Emits "strategy-set" event

**Error codes:**
- `err-not-authorized (u101)` - Only contract owner can set strategy
- `err-invalid-allocation (u108)` - Strategy uses wrong asset
- `err-strategy-not-set (u107)` - Strategy call failed

### Step 3: Allocate Idle Assets to Strategy

After users deposit into the vault, assets remain "idle" until allocated to a strategy. The vault owner allocates these assets:

**Contract Call:**

```clarity
;; Allocate 1000 sBTC from vault to strategy
(contract-call? .sbtc-vault allocate-to-strategy u1000 .simple-yield-strategy)
```

**What happens:**
1. Vault verifies strategy is the active one
2. Vault checks it has enough idle assets
3. Vault transfers sBTC tokens to strategy contract
4. Vault calls strategy's `deposit()` function
5. Strategy updates its `total-assets-deposited`
6. Vault decreases `idle-assets` counter
7. Emits "allocated-to-strategy" event

**Error codes:**
- `err-not-authorized (u101)` - Only owner can allocate
- `err-zero-amount (u102)` - Amount must be > 0
- `err-strategy-not-set (u107)` - No active strategy
- `err-insufficient-balance (u103)` - Not enough idle assets

### Step 4: Harvest Yields

The keeper (or vault owner) periodically calls `harvest()` to realize yields:

**Contract Call:**

```clarity
;; Harvest yields from strategy
(contract-call? .simple-yield-strategy harvest)
```

**What happens:**
1. Strategy calculates pending yield based on time elapsed
2. Strategy adds pending yield to `accumulated-yield`
3. Strategy resets `last-harvest-block` to current block
4. Returns new total assets
5. Emits "strategy-harvest" event

**Yield Calculation:**

The simple strategy uses time-based yield accrual:

```clarity
yield = (principal * apy_bps * blocks_elapsed) / (bps_denominator * blocks_per_year)
```

Where:
- `principal` = total deposited assets
- `apy_bps` = 1000 (10%)
- `blocks_elapsed` = blocks since last harvest
- `bps_denominator` = 10000
- `blocks_per_year` = 52560 (~10 min blocks)

### Step 5: Withdraw from Strategy

When users want to withdraw from the vault, the owner may need to withdraw assets from the strategy first:

**Contract Call:**

```clarity
;; Withdraw 500 sBTC from strategy back to vault
(contract-call? .sbtc-vault withdraw-from-strategy u500 .simple-yield-strategy)
```

**What happens:**
1. Vault verifies strategy is active
2. Vault calls strategy's `withdraw(amount, recipient)`
3. Strategy harvests any pending yield first
4. Strategy transfers assets back to vault
5. Vault increases `idle-assets` counter
6. Emits "withdrawn-from-strategy" event

## Complete Workflow Example

Here's a full sequence showing user deposits, strategy allocation, yield generation, and withdrawal:

```clarity
;; 1. User deposits 10000 sBTC into vault
(contract-call? .sbtc-vault deposit u10000 tx-sender u10000)
;; Returns: (ok u10000) - minted 10000 shares

;; 2. Vault owner sets strategy
(contract-call? .sbtc-vault set-strategy .simple-yield-strategy)
;; Returns: (ok true)

;; 3. Vault owner allocates 10000 sBTC to strategy
(contract-call? .sbtc-vault allocate-to-strategy u10000 .simple-yield-strategy)
;; Returns: (ok true)

;; 4. Wait for blocks to pass (simulate time)
;; ... time passes ...

;; 5. Keeper harvests yields
(contract-call? .simple-yield-strategy harvest)
;; Returns: (ok u10050) - now have 10050 total (10000 principal + 50 yield)

;; 6. User redeems 5000 shares
(contract-call? .sbtc-vault redeem u5000 tx-sender tx-sender u0)
;; Vault may need to withdraw from strategy first if idle assets < 5025
```

## Strategy Monitoring

Both the vault and strategy expose read-only functions to monitor status:

**Vault Info:**

```clarity
(contract-call? .sbtc-vault get-vault-info)
```

Returns:
```clarity
{
  total-assets: uint,      ;; Total sBTC in vault system
  idle-assets: uint,       ;; sBTC not allocated to strategy
  active-strategy: (optional principal),
  total-shares: uint,      ;; Vault shares in circulation
  underlying-asset: principal  ;; sBTC token address
}
```

**Strategy Info:**

```clarity
(contract-call? .simple-yield-strategy get-strategy-info)
```

Returns:
```clarity
{
  total-deposited: uint,        ;; sBTC deposited into strategy
  accumulated-yield: uint,      ;; Harvested yield so far
  pending-yield: uint,          ;; Yield not yet harvested
  last-harvest-block: uint,     ;; Block of last harvest
  blocks-since-harvest: uint,   ;; Blocks elapsed
  harvest-threshold: uint,      ;; Min blocks between harvests
  annual-apy-bps: uint         ;; APY in basis points (1000 = 10%)
}
```

## Front-End Integration

### Example: Web Application Using Stacks.js

```typescript
import { openContractCall } from '@stacks/connect';
import {
  uintCV,
  principalCV,
  contractPrincipalCV,
  PostConditionMode
} from '@stacks/transactions';

// 1. Deposit into Vault
async function depositToVault(amount: number, userAddress: string) {
  const functionArgs = [
    uintCV(amount),                    // assets
    principalCV(userAddress),          // receiver
    uintCV(amount * 0.99)              // min-shares (1% slippage)
  ];

  await openContractCall({
    contractAddress: 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM',
    contractName: 'sbtc-vault',
    functionName: 'deposit',
    functionArgs,
    postConditionMode: PostConditionMode.Deny,
    network: 'devnet',
    onFinish: (data) => {
      console.log('Deposit successful:', data.txId);
    }
  });
}

// 2. Withdraw from Vault
async function withdrawFromVault(
  assets: number,
  receiver: string,
  owner: string,
  maxShares: number
) {
  const functionArgs = [
    uintCV(assets),
    principalCV(receiver),
    principalCV(owner),
    uintCV(maxShares)
  ];

  await openContractCall({
    contractAddress: 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM',
    contractName: 'sbtc-vault',
    functionName: 'withdraw',
    functionArgs,
    postConditionMode: PostConditionMode.Deny,
    network: 'devnet',
    onFinish: (data) => {
      console.log('Withdrawal successful:', data.txId);
    }
  });
}

// 3. Get Vault Status (Read-Only)
async function getVaultInfo() {
  const response = await fetch(
    'https://stacks-node-api.devnet.stacks.co/v2/contracts/call-read/ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM/sbtc-vault/get-vault-info',
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        sender: 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM',
        arguments: []
      })
    }
  );

  const data = await response.json();
  return data.result;
}

// 4. Get User's Share Balance
async function getUserBalance(userAddress: string) {
  const response = await fetch(
    'https://stacks-node-api.devnet.stacks.co/v2/contracts/call-read/ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM/sbtc-vault/get-balance',
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        sender: userAddress,
        arguments: [principalCV(userAddress).serialize().toString('hex')]
      })
    }
  );

  const data = await response.json();
  return data.result;
}

// 5. Preview Deposit (Calculate Shares)
async function previewDeposit(assets: number) {
  const response = await fetch(
    'https://stacks-node-api.devnet.stacks.co/v2/contracts/call-read/ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM/sbtc-vault/preview-deposit',
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        sender: 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM',
        arguments: [uintCV(assets).serialize().toString('hex')]
      })
    }
  );

  const data = await response.json();
  return data.result; // Returns shares user would receive
}

// 6. Check Strategy Status
async function getStrategyInfo() {
  const response = await fetch(
    'https://stacks-node-api.devnet.stacks.co/v2/contracts/call-read/ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM/simple-yield-strategy/get-strategy-info',
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        sender: 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM',
        arguments: []
      })
    }
  );

  const data = await response.json();
  return data.result;
}
```

### Example: React Component for Vault Interaction

```tsx
import React, { useState, useEffect } from 'react';
import { useConnect } from '@stacks/connect-react';

export function VaultDashboard() {
  const { doContractCall } = useConnect();
  const [vaultInfo, setVaultInfo] = useState<any>(null);
  const [strategyInfo, setStrategyInfo] = useState<any>(null);
  const [depositAmount, setDepositAmount] = useState('');
  const [userBalance, setUserBalance] = useState('0');

  useEffect(() => {
    // Poll vault and strategy info every 10 seconds
    const interval = setInterval(async () => {
      const vault = await getVaultInfo();
      const strategy = await getStrategyInfo();
      const balance = await getUserBalance(userAddress);

      setVaultInfo(vault);
      setStrategyInfo(strategy);
      setUserBalance(balance);
    }, 10000);

    return () => clearInterval(interval);
  }, []);

  const handleDeposit = async () => {
    await depositToVault(
      parseInt(depositAmount),
      userAddress
    );
  };

  const calculateAPY = () => {
    if (!strategyInfo) return '0';
    return (strategyInfo.annual_apy_bps / 100).toFixed(2);
  };

  const calculateYield = () => {
    if (!strategyInfo) return '0';
    const totalGains =
      strategyInfo.accumulated_yield +
      strategyInfo.pending_yield;
    return totalGains.toString();
  };

  return (
    <div className="vault-dashboard">
      <h1>sBTC Vault Dashboard</h1>

      <div className="stats">
        <div className="stat-card">
          <h3>Total Value Locked</h3>
          <p>{vaultInfo?.total_assets || '0'} sBTC</p>
        </div>

        <div className="stat-card">
          <h3>Current APY</h3>
          <p>{calculateAPY()}%</p>
        </div>

        <div className="stat-card">
          <h3>Your Shares</h3>
          <p>{userBalance} vsBTC</p>
        </div>

        <div className="stat-card">
          <h3>Total Yield Generated</h3>
          <p>{calculateYield()} sBTC</p>
        </div>
      </div>

      <div className="deposit-section">
        <h2>Deposit sBTC</h2>
        <input
          type="number"
          value={depositAmount}
          onChange={(e) => setDepositAmount(e.target.value)}
          placeholder="Amount to deposit"
        />
        <button onClick={handleDeposit}>
          Deposit
        </button>
      </div>

      <div className="strategy-info">
        <h2>Strategy Status</h2>
        <table>
          <tbody>
            <tr>
              <td>Strategy Type</td>
              <td>Simple Yield (10% APY)</td>
            </tr>
            <tr>
              <td>Assets Deployed</td>
              <td>{strategyInfo?.total_deposited || '0'} sBTC</td>
            </tr>
            <tr>
              <td>Idle Assets</td>
              <td>{vaultInfo?.idle_assets || '0'} sBTC</td>
            </tr>
            <tr>
              <td>Accumulated Yield</td>
              <td>{strategyInfo?.accumulated_yield || '0'} sBTC</td>
            </tr>
            <tr>
              <td>Pending Yield</td>
              <td>{strategyInfo?.pending_yield || '0'} sBTC</td>
            </tr>
            <tr>
              <td>Last Harvest</td>
              <td>{strategyInfo?.last_harvest_block || '0'}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>
  );
}
```

## Generating Demo Yields for Testing

### Using Clarinet Console

The simplest way to test yield generation is using the Clarinet console:

```bash
clarinet console
```

**Test Sequence:**

```clarity
;; 1. Setup: Mint test sBTC tokens (if using mock asset)
(contract-call? .asset mint u100000 tx-sender)

;; 2. Deposit into vault
(contract-call? .sbtc-vault deposit u10000 tx-sender u10000)

;; 3. Set strategy
(contract-call? .sbtc-vault set-strategy .simple-yield-strategy)

;; 4. Allocate to strategy
(contract-call? .sbtc-vault allocate-to-strategy u10000 .simple-yield-strategy)

;; 5. Advance blockchain to simulate time passing
::advance_chain_tip 1000  ;; Advance 1000 blocks (~7 days)

;; 6. Check pending yield
(contract-call? .simple-yield-strategy get-strategy-info)
;; You should see pending-yield > 0

;; 7. Harvest to realize gains
(contract-call? .simple-yield-strategy harvest)

;; 8. Check updated totals
(contract-call? .sbtc-vault total-assets)
;; Should be > 10000 (original deposit + yield)

;; 9. User can now withdraw more than they deposited
(contract-call? .sbtc-vault redeem u5000 tx-sender tx-sender u0)
;; Will receive slightly more sBTC than 5000 due to yield
```

### Using Vitest Tests

Create a test file `tests/sbtc-vault-strategy.test.ts`:

```typescript
import { describe, expect, it, beforeEach } from "vitest";
import { Cl } from "@stacks/transactions";

const accounts = simnet.getAccounts();
const deployer = accounts.get("deployer")!;
const user1 = accounts.get("wallet_1")!;

describe("sBTC Vault with Strategy Integration", () => {
  beforeEach(() => {
    // Reset simnet between tests
  });

  it("should generate yield over time", () => {
    // 1. User deposits
    const depositResult = simnet.callPublicFn(
      "sbtc-vault",
      "deposit",
      [Cl.uint(10000), Cl.principal(user1), Cl.uint(10000)],
      user1
    );
    expect(depositResult.result).toBeOk(Cl.uint(10000));

    // 2. Owner sets strategy
    const setStrategyResult = simnet.callPublicFn(
      "sbtc-vault",
      "set-strategy",
      [Cl.contractPrincipal(deployer, "simple-yield-strategy")],
      deployer
    );
    expect(setStrategyResult.result).toBeOk(Cl.bool(true));

    // 3. Owner allocates to strategy
    const allocateResult = simnet.callPublicFn(
      "sbtc-vault",
      "allocate-to-strategy",
      [
        Cl.uint(10000),
        Cl.contractPrincipal(deployer, "simple-yield-strategy")
      ],
      deployer
    );
    expect(allocateResult.result).toBeOk(Cl.bool(true));

    // 4. Advance time (simulate 30 days = ~4380 blocks)
    simnet.mineEmptyBlocks(4380);

    // 5. Check strategy info before harvest
    const strategyInfoBefore = simnet.callReadOnlyFn(
      "simple-yield-strategy",
      "get-strategy-info",
      [],
      deployer
    );
    console.log("Strategy info before harvest:", strategyInfoBefore.result);

    // 6. Harvest yields
    const harvestResult = simnet.callPublicFn(
      "simple-yield-strategy",
      "harvest",
      [],
      deployer
    );
    expect(harvestResult.result).toBeOk();

    // 7. Check strategy info after harvest
    const strategyInfoAfter = simnet.callReadOnlyFn(
      "simple-yield-strategy",
      "get-strategy-info",
      [],
      deployer
    );

    const info = strategyInfoAfter.result.expectOk().expectTuple();
    const accumulatedYield = info['accumulated-yield'].expectUint();

    // With 10% APY over ~30 days, expect ~0.83% yield
    // 10000 * 0.0083 = 83 (approximate)
    expect(accumulatedYield).toBeGreaterThan(80);
    expect(accumulatedYield).toBeLessThan(100);

    // 8. User redeems shares
    const redeemResult = simnet.callPublicFn(
      "sbtc-vault",
      "redeem",
      [
        Cl.uint(10000),  // All shares
        Cl.principal(user1),
        Cl.principal(user1),
        Cl.uint(0)
      ],
      user1
    );

    // User receives original deposit + yield
    const assetsReceived = redeemResult.result.expectOk().expectUint();
    expect(assetsReceived).toBeGreaterThan(10000);
  });

  it("should track multiple harvests correctly", () => {
    // Deposit and allocate
    simnet.callPublicFn(
      "sbtc-vault",
      "deposit",
      [Cl.uint(10000), Cl.principal(user1), Cl.uint(10000)],
      user1
    );

    simnet.callPublicFn(
      "sbtc-vault",
      "set-strategy",
      [Cl.contractPrincipal(deployer, "simple-yield-strategy")],
      deployer
    );

    simnet.callPublicFn(
      "sbtc-vault",
      "allocate-to-strategy",
      [Cl.uint(10000), Cl.contractPrincipal(deployer, "simple-yield-strategy")],
      deployer
    );

    // Harvest multiple times
    const harvests = [];

    for (let i = 0; i < 3; i++) {
      simnet.mineEmptyBlocks(1000);  // ~7 days

      const harvestResult = simnet.callPublicFn(
        "simple-yield-strategy",
        "harvest",
        [],
        deployer
      );

      harvests.push(harvestResult.result.expectOk().expectUint());
    }

    // Each harvest should increase total assets
    expect(harvests[1]).toBeGreaterThan(harvests[0]);
    expect(harvests[2]).toBeGreaterThan(harvests[1]);

    const finalInfo = simnet.callReadOnlyFn(
      "simple-yield-strategy",
      "get-strategy-info",
      [],
      deployer
    );

    const info = finalInfo.result.expectOk().expectTuple();
    const totalYield = info['accumulated-yield'].expectUint();

    // After 3 harvests (~21 days), expect ~0.58% yield
    expect(totalYield).toBeGreaterThan(50);
  });
});
```

**Run the tests:**

```bash
npm test -- sbtc-vault-strategy.test.ts
```

### Simulating Different Yield Scenarios

You can adjust the strategy's APY in testing by modifying constants:

**In `simple-yield-strategy.clar`:**

```clarity
;; Change these constants for different yield scenarios
(define-constant annual-apy-bps u1000)  ;; 10% (change to u2000 for 20%, etc.)
(define-constant blocks-per-year u52560)  ;; Adjust for different block times
```

**Quick Yield Simulation (for demos):**

Temporarily increase APY and decrease blocks-per-year:

```clarity
(define-constant annual-apy-bps u50000)  ;; 500% APY (unrealistic but fast)
(define-constant blocks-per-year u100)   ;; Short "year" for quick testing
```

Now advancing just 10 blocks will show significant yield!

## Advanced: Compound Strategy

The `compound-strategy.clar` automatically reinvests yields for exponential growth:

```clarity
;; Set compound strategy instead
(contract-call? .sbtc-vault set-strategy .compound-strategy)

;; Allocate assets
(contract-call? .sbtc-vault allocate-to-strategy u10000 .compound-strategy)

;; Each harvest automatically compounds
(contract-call? .compound-strategy harvest)  ;; First compound
::advance_chain_tip 4380  ;; Wait ~30 days
(contract-call? .compound-strategy harvest)  ;; Second compound

;; Check gains
(contract-call? .compound-strategy get-strategy-info)
;; total-gains shows profit from compounding
```

## Keeper Automation

For production, set up a keeper service to automatically harvest:

```typescript
// keeper-service.ts
import { makeContractCall } from '@stacks/transactions';
import { StacksTestnet } from '@stacks/network';

async function keeperLoop() {
  while (true) {
    // Check if harvest is needed
    const shouldHarvest = await checkHarvestTrigger();

    if (shouldHarvest) {
      // Call harvest
      await makeContractCall({
        contractAddress: 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM',
        contractName: 'simple-yield-strategy',
        functionName: 'harvest',
        functionArgs: [],
        senderKey: process.env.KEEPER_PRIVATE_KEY,
        network: new StacksTestnet(),
      });

      console.log('Harvest executed');
    }

    // Wait 1 hour
    await new Promise(resolve => setTimeout(resolve, 3600000));
  }
}

async function checkHarvestTrigger() {
  const response = await fetch(
    'https://stacks-node-api.testnet.stacks.co/v2/contracts/call-read/ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM/simple-yield-strategy/harvest-trigger',
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        sender: 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM',
        arguments: []
      })
    }
  );

  const data = await response.json();
  return data.result === 'true';
}

keeperLoop();
```

## Security Considerations

### For Vault Owners

1. **Strategy Verification** - Always verify strategy contracts before setting them
2. **Gradual Allocation** - Start with small allocations to test strategies
3. **Emergency Withdrawals** - Keep emergency-withdraw function accessible
4. **Access Control** - Only contract owner can set/allocate strategies

### For Users

1. **Slippage Protection** - Always set reasonable `min-shares` when depositing
2. **Share Value** - Monitor share-to-asset ratio (can increase with yield)
3. **Withdrawal Timing** - Withdrawals may require time if assets are locked in strategy

### For Strategy Developers

1. **Authorization** - Enforce that only vault can call `deposit()`/`withdraw()`
2. **Reentrancy** - Be careful with external calls
3. **Yield Calculation** - Ensure math doesn't overflow
4. **Emergency Access** - Implement `emergency-withdraw()` for vault

## Troubleshooting

### "Strategy not set" error

**Problem:** Calling allocate-to-strategy before setting strategy

**Solution:**
```clarity
(contract-call? .sbtc-vault set-strategy .simple-yield-strategy)
```

### "Insufficient balance" error

**Problem:** Trying to allocate more than idle assets

**Solution:** Check idle assets first:
```clarity
(contract-call? .sbtc-vault get-vault-info)
;; Only allocate up to idle-assets amount
```

### Yield not generating

**Problem:** No yield showing in strategy

**Solution:** Check:
1. Assets are actually deposited to strategy
2. Blocks have advanced (use `::advance_chain_tip` in console)
3. Harvest has been called to realize yield

### Withdrawal fails

**Problem:** Cannot withdraw from vault

**Solution:**
1. Check if strategy has enough liquidity
2. Owner may need to withdraw from strategy first:
```clarity
(contract-call? .sbtc-vault withdraw-from-strategy u1000 .simple-yield-strategy)
```

## Summary

Connecting strategies to vaults involves:

1. Deploy strategy contract implementing `strategy-trait`
2. Call `set-strategy()` on vault (owner only)
3. Call `allocate-to-strategy()` to deploy capital
4. Periodically call `harvest()` to realize yields
5. Call `withdraw-from-strategy()` when liquidity needed

The system is flexible and modular - vaults can switch strategies, and strategies can implement any yield logic while conforming to the standard interface.
