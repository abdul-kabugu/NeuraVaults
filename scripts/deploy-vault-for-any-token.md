# Deploy Vault for Any SIP-010 Token

This guide explains how to deploy a vault for any SIP-010 token (STX wrappers, USDA, or custom tokens) using the same contract architecture.

## Overview

The vault contract uses a **hardcoded underlying asset** approach. This means:
- Each vault instance is specific to ONE token
- You deploy a separate vault contract for each token you want to support
- The token address is set as a constant in the contract

## Step-by-Step Guide

### 1. Choose Your Target Token

Identify the SIP-010 token you want to create a vault for:

**Common Testnet Tokens:**
- sBTC: `ST1F7QA2MDF17S807EPA36TSS8AMEFY4KA9TVGWXT.sbtc-token` (may not exist)
- Wrapped STX: Deploy your own or find existing
- USDA: Find testnet deployment
- Custom test token: Use the `asset.clar` contract from this project

**Mainnet Tokens (examples):**
- sBTC: `SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-token`
- ALEX: `SP3K8BC0PPEVCV7NZ6QSRWPQ2JE9E5B6N3PA0KBR9.age000-governance-token`
- STX (wrapped): Various implementations
- USDA: Various implementations

### 2. Create a New Vault Contract

Copy the `sbtc-vault.clar` template and customize it:

```bash
# Copy template
cp contracts/sbtc-vault.clar contracts/usda-vault.clar
```

### 3. Customize the Contract

Edit your new vault contract (e.g., `usda-vault.clar`):

#### A. Update the token constant (line 12):
```clarity
;; Change from:
(define-constant SBTC-TOKEN 'ST1F7QA2MDF17S807EPA36TSS8AMEFY4KA9TVGWXT.sbtc-token)

;; To your token:
(define-constant USDA-TOKEN 'SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR.usda-token)
```

#### B. Update the vault token name and symbol (lines 53-61):
```clarity
(define-read-only (get-name)
    (ok "USDA Vault Shares")  ;; Customize name
)

(define-read-only (get-symbol)
    (ok "vUSDA")  ;; Customize symbol
)
```

#### C. Update the asset() function (line 83):
```clarity
(define-read-only (asset)
    (ok USDA-TOKEN)  ;; Use your constant
)
```

#### D. Update all contract-call references:

Find and replace all occurrences of `'ST1F7QA2MDF17S807EPA36TSS8AMEFY4KA9TVGWXT.sbtc-token` with your token address.

Lines to update:
- Line 192 (deposit function)
- Line 224 (mint function)
- Line 289 (withdraw function)
- Line 336 (redeem function)
- Line 388 (set-strategy function)
- Line 417 (allocate-to-strategy function)

#### E. Update the constant reference in get-vault-info (line 479):
```clarity
underlying-asset: USDA-TOKEN  ;; Use your constant name
```

### 4. Add Contract to Clarinet.toml

```toml
[contracts.usda-vault]
path = "contracts/usda-vault.clar"
epoch = "latest"
```

### 5. Validate the Contract

```bash
clarinet check
```

Fix any errors that appear.

### 6. Generate Deployment Plan

For testnet:
```bash
clarinet deployments generate --testnet --medium-cost
```

### 7. Create Minimal Deployment Plan

Copy `deployments/sbtc-vault-only.testnet-plan.yaml` and modify:

```bash
cp deployments/sbtc-vault-only.testnet-plan.yaml deployments/usda-vault-only.testnet-plan.yaml
```

Edit the new file:
- Change the `id` and `name`
- Replace `sbtc-vault` with `usda-vault` in the contract-publish section
- Update the `path` to point to your new contract
- Update costs if needed (run `clarinet deployments generate` to get accurate costs)

### 8. Deploy

```bash
clarinet deployments apply -p "deployments/usda-vault-only.testnet-plan.yaml" --no-dashboard
```

### 9. Verify Deployment

Follow the verification guide in `scripts/verify-testnet-deployment.md`, replacing:
- Contract name: `usda-vault`
- Token address: Your USDA token address
- Symbol: `vUSDA`

## Example: STX Vault

For native STX (not wrapped), you'll need a wrapper contract first since the vault expects SIP-010 tokens.

### Option 1: Use Wrapped STX (wSTX)

Find or deploy a wSTX contract that wraps native STX into a SIP-010 token, then create a vault for it.

### Option 2: Modify Vault for Native STX

This requires more significant changes:
- Replace `contract-call?` to token with `stx-transfer?`
- Remove SIP-010 trait implementation
- Handle native STX transfers differently

**Note:** This is more complex and not covered in detail here.

## Quick Reference: Contract Customization Checklist

- [ ] Copy base vault contract
- [ ] Update constant name (e.g., `SBTC-TOKEN` → `USDA-TOKEN`)
- [ ] Update constant value (token contract address)
- [ ] Update `get-name()` return value
- [ ] Update `get-symbol()` return value
- [ ] Update `asset()` return value
- [ ] Find/replace all hardcoded token addresses (6 locations)
- [ ] Update `get-vault-info()` constant reference
- [ ] Add to Clarinet.toml
- [ ] Run `clarinet check`
- [ ] Create deployment plan
- [ ] Deploy to testnet
- [ ] Verify deployment
- [ ] Test deposit/withdraw with small amounts

## Multiple Token Support in One Deployment

If you want to support multiple tokens, deploy one vault contract per token:

```
Your Deployer Address
├── sbtc-vault (for sBTC)
├── usda-vault (for USDA)
├── alex-vault (for ALEX)
└── xbtc-vault (for xBTC)
```

Each vault operates independently with its own:
- Total assets
- Share supply
- Strategies (can be shared or unique)
- Governance/owner settings

## Advanced: Template-Based Approach (Future Enhancement)

For a more scalable approach, you could:

1. **Create a factory contract** that deploys vault instances
2. **Use traits more extensively** to pass tokens as parameters
3. **Implement dynamic contract-call** (complex in Clarity)

However, the current approach (one contract per token) is:
- ✅ Simpler to audit
- ✅ More gas-efficient at runtime
- ✅ Easier to upgrade/manage individually
- ✅ Standard practice in DeFi (similar to how Compound has separate cToken contracts)

## Cost Estimates

Per vault deployment on testnet:
- SIP-010 trait: ~6.7 STX (shared, only deploy once)
- Strategy trait: ~6.7 STX (shared, only deploy once)
- Vault contract: ~6.8 STX (per token)

**First vault:** ~20.2 STX
**Additional vaults:** ~6.8 STX each (traits already deployed)

## Mainnet Deployment

For mainnet, follow the same process but:

1. Use `--mainnet` flag instead of `--testnet`
2. Update `settings/Mainnet.toml` with your mainnet keys
3. Verify token addresses are mainnet contracts
4. Test thoroughly on testnet first!
5. Consider using `--high-cost` for faster deployment
6. Audit your contract before deploying
7. Have much more STX ready (10-20x testnet costs)

## Troubleshooting

### "Contract not found" during deployment
- Ensure trait contracts (sip-010-trait, strategy-trait) are deployed first
- Check deployment order in your plan.yaml

### "Invalid principal" errors
- Verify token address format: `'ADDRESS.contract-name`
- Check the token exists on your target network
- Use single quotes in Clarity code

### "Cost exceeds maximum"
- Use `--high-cost` flag
- Split deployment into multiple batches
- Increase deployment_fee_rate in network settings

### Type errors after customization
- Run `clarinet check` to see specific error locations
- Ensure constant names match throughout
- Check that all token references use the same format

## Need Help?

- Clarinet Docs: https://docs.hiro.so/stacks/clarinet
- Clarity Book: https://book.clarity-lang.org
- Stacks Discord: https://discord.gg/stacks
