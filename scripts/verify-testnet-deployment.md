# sBTC Vault Testnet Verification Guide

## Step 1: Check Contract Deployment

Visit the Stacks Explorer to verify your contract was deployed successfully:

```
https://explorer.hiro.so/txid/[TRANSACTION_ID]?chain=testnet
```

Or check your deployed contracts:
```
https://explorer.hiro.so/address/ST3CC2E8Q38R6S4P8A5JKZZ2T15CJEG6HG44ZME4M?chain=testnet
```

## Step 2: Verify Contract Functions

Use the Stacks CLI or explorer to call read-only functions:

### Check the underlying asset:
```bash
stx call-read-only-function ST3CC2E8Q38R6S4P8A5JKZZ2T15CJEG6HG44ZME4M sbtc-vault asset --network testnet
```

Expected output:
```clarity
(ok 'ST1F7QA2MDF17S807EPA36TSS8AMEFY4KA9TVGWXT.sbtc-token)
```

### Check vault info:
```bash
stx call-read-only-function ST3CC2E8Q38R6S4P8A5JKZZ2T15CJEG6HG44ZME4M sbtc-vault get-vault-info --network testnet
```

Expected output:
```clarity
(ok {
  total-assets: u0,
  idle-assets: u0,
  active-strategy: none,
  total-shares: u0,
  underlying-asset: 'ST1F7QA2MDF17S807EPA36TSS8AMEFY4KA9TVGWXT.sbtc-token
})
```

### Check vault token details:
```bash
stx call-read-only-function ST3CC2E8Q38R6S4P8A5JKZZ2T15CJEG6HG44ZME4M sbtc-vault get-name --network testnet
stx call-read-only-function ST3CC2E8Q38R6S4P8A5JKZZ2T15CJEG6HG44ZME4M sbtc-vault get-symbol --network testnet
stx call-read-only-function ST3CC2E8Q38R6S4P8A5JKZZ2T15CJEG6HG44ZME4M sbtc-vault get-decimals --network testnet
```

Expected outputs:
```clarity
(ok "sBTC Vault Shares")
(ok "vsBTC")
(ok u8)
```

## Step 3: Test Basic Functionality (Optional but Recommended)

To test deposits, you'll need some sBTC testnet tokens first. Once you have them:

### Approve the vault to spend your sBTC:
```bash
stx call-public-function 'ST1F7QA2MDF17S807EPA36TSS8AMEFY4KA9TVGWXT.sbtc-token' transfer \
  '(u1000000, tx-sender, 'ST3CC2E8Q38R6S4P8A5JKZZ2T15CJEG6HG44ZME4M, none)' \
  --network testnet --confirm
```

Wait, actually sBTC uses direct transfer in the deposit function, so you don't need approval.

### Make a test deposit:
```bash
stx call-public-function ST3CC2E8Q38R6S4P8A5JKZZ2T15CJEG6HG44ZME4M sbtc-vault deposit \
  '(u1000000, tx-sender, u1000000)' \
  --network testnet --confirm
```

Parameters:
- `u1000000` - amount of sBTC to deposit (1 sBTC = 100,000,000 satoshis, so this is 0.01 sBTC)
- `tx-sender` - receiver of vault shares (yourself)
- `u1000000` - minimum shares expected (slippage protection, 1:1 ratio initially)

### Check your vault share balance:
```bash
stx call-read-only-function ST3CC2E8Q38R6S4P8A5JKZZ2T15CJEG6HG44ZME4M sbtc-vault get-balance \
  '(your-testnet-address)' \
  --network testnet
```

### Preview conversion rates:
```bash
# How many shares for 1 million sat sBTC?
stx call-read-only-function ST3CC2E8Q38R6S4P8A5JKZZ2T15CJEG6HG44ZME4M sbtc-vault preview-deposit \
  '(u1000000)' \
  --network testnet

# How much sBTC for redeeming 1 million shares?
stx call-read-only-function ST3CC2E8Q38R6S4P8A5JKZZ2T15CJEG6HG44ZME4M sbtc-vault preview-redeem \
  '(u1000000)' \
  --network testnet
```

## Step 4: Monitor Events

Check for emitted events in the transaction logs:
- `vault-initialized` - not applicable (no initialization function in this version)
- `deposit` events from the implicit print statements
- `strategy-set` - if you set a strategy

## Contract Functions Reference

### Read-Only Functions:
- `asset()` - Returns sBTC token contract
- `total-assets()` - Total sBTC in vault
- `convert-to-shares(assets)` - Calculate shares for assets
- `convert-to-assets(shares)` - Calculate assets for shares
- `preview-deposit(assets)` - Preview deposit output
- `preview-redeem(shares)` - Preview redeem output
- `get-vault-info()` - All vault state
- `get-balance(who)` - Vault share balance
- `allowance(owner, spender)` - Withdrawal allowance

### Public Functions:
- `deposit(assets, receiver, min-shares)` - Deposit sBTC
- `mint(shares, receiver, max-assets)` - Mint exact shares
- `withdraw(assets, receiver, owner, max-shares)` - Withdraw sBTC
- `redeem(shares, receiver, owner, min-assets)` - Redeem shares
- `approve(spender, amount)` - Approve share spending
- `set-strategy(strategy)` - Set yield strategy (owner only)
- `allocate-to-strategy(amount, strategy)` - Allocate to strategy (owner only)
- `withdraw-from-strategy(amount, strategy)` - Withdraw from strategy (owner only)

## Troubleshooting

### Contract Not Found
- Wait a few minutes after deployment - testnet can be slow
- Verify transaction was confirmed: check explorer link above
- Ensure you're using the correct contract address

### Function Call Fails
- Check you have enough sBTC for deposits
- Verify function parameters match expected types
- For owner-only functions, ensure you're calling from the deployer address

### sBTC Token Not Working
- The sBTC token address `ST1F7QA2MDF17S807EPA36TSS8AMEFY4KA9TVGWXT.sbtc-token` may not exist on testnet
- You might need to use a different testnet SIP-010 token for testing
- Or deploy your own test token using the `asset.clar` contract

## Next Steps

Once verified, you can:
1. Deploy yield strategies (simple-yield-strategy, compound-strategy)
2. Connect strategies to the vault using `set-strategy`
3. Allocate idle funds to strategies for yield generation
4. Deploy the keeper contract for automated harvesting
