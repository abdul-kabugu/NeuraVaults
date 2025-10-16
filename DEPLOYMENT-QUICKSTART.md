# Vault Deployment Quick Start

## Current Status: sBTC Vault Ready for Testnet

Everything is prepared for deploying your sBTC vault to Stacks testnet!

### What's Ready:

✅ **Contract**: `contracts/sbtc-vault.clar`
- Underlying token: `ST1F7QA2MDF17S807EPA36TSS8AMEFY4KA9TVGWXT.sbtc-token`
- Vault shares: vsBTC (sBTC Vault Shares)
- Full ERC-4626 implementation
- Strategy management included

✅ **Deployment Plan**: `deployments/sbtc-vault-only.testnet-plan.yaml`
- Deploys: sip-010-trait, strategy-trait, sbtc-vault
- Cost: ~20.24 STX total
- Network: Testnet
- Deployer: ST3CC2E8Q38R6S4P8A5JKZZ2T15CJEG6HG44ZME4M

✅ **Validated**: Passed `clarinet check`

### Deploy Now (3 steps):

1. **Ensure you have STX in your deployer account**
   - Address: `ST3CC2E8Q38R6S4P8A5JKZZ2T15CJEG6HG44ZME4M`
   - Need: 25-30 STX (covers deployment + fees)
   - Get testnet STX: https://explorer.hiro.so/sandbox/faucet?chain=testnet

2. **Run the deployment command:**
   ```bash
   clarinet deployments apply -p "deployments\sbtc-vault-only.testnet-plan.yaml" --no-dashboard
   ```

3. **Confirm when prompted:**
   ```
   Continue [Y/n]? Y
   ```

### After Deployment:

📋 **Verify**: Follow `scripts/verify-testnet-deployment.md`

📝 **Check explorer**:
```
https://explorer.hiro.so/address/ST3CC2E8Q38R6S4P8A5JKZZ2T15CJEG6HG44ZME4M?chain=testnet
```

### Deploy for Other Tokens:

📚 **Full guide**: `scripts/deploy-vault-for-any-token.md`

**Quick steps:**
1. Copy `contracts/sbtc-vault.clar` → `contracts/your-token-vault.clar`
2. Replace token constant and addresses (6 locations)
3. Update vault name/symbol
4. Add to `Clarinet.toml`
5. Run `clarinet check`
6. Generate deployment plan
7. Deploy!

### Example: USDA Vault

```clarity
;; In your new vault contract:
(define-constant USDA-TOKEN 'SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR.usda-token)

(define-read-only (get-name)
    (ok "USDA Vault Shares")
)

(define-read-only (get-symbol)
    (ok "vUSDA")
)
```

Then replace all 6 occurrences of the sBTC token address with your USDA token address.

### Important Notes:

⚠️ **Token Address**: The sBTC token `ST1F7QA2MDF17S807EPA36TSS8AMEFY4KA9TVGWXT.sbtc-token` may not exist on testnet. You might need to:
- Use the test `asset.clar` contract instead
- Find an alternative testnet SIP-010 token
- Deploy your own test token first

⚠️ **Mainnet**: Do NOT deploy to mainnet without:
- Thorough testing on testnet
- Professional security audit
- Verification of token addresses
- Much more STX (10-20x testnet costs)

### Architecture Notes:

This vault follows the **one-contract-per-token** pattern:
- Each token gets its own vault contract instance
- Token address is hardcoded as a constant
- Simpler, more auditable, more gas-efficient
- Standard practice in DeFi (like Compound's cTokens)

### Need More Info?

- **Deployment**: `scripts/deploy-vault-for-any-token.md`
- **Verification**: `scripts/verify-testnet-deployment.md`
- **Contract code**: `contracts/sbtc-vault.clar` (well commented)
- **Clarinet docs**: https://docs.hiro.so/stacks/clarinet
- **Clarity book**: https://book.clarity-lang.org

### Troubleshooting:

**"Insufficient funds"**: Get more testnet STX from faucet
**"Contract already exists"**: You've already deployed, check explorer
**"Invalid token"**: Token address might be wrong or token doesn't exist
**"Transaction stuck"**: Testnet can be slow, wait 5-10 minutes

### Next Steps After Successful Deployment:

1. ✅ Verify deployment works (read-only calls)
2. ✅ Test deposit/withdraw with small amounts
3. ✅ Deploy yield strategies (optional)
4. ✅ Connect strategies to vault
5. ✅ Deploy keeper for auto-harvesting (optional)
6. ✅ Build frontend interface
7. ✅ Audit before mainnet deployment

Good luck with your deployment! 🚀
