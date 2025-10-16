import { describe, expect, it, beforeEach } from "vitest";
import { Cl } from "@stacks/transactions";

// Test constants
const accounts = simnet.getAccounts();
const deployer = accounts.get("deployer")!;
const wallet1 = accounts.get("wallet_1")!;
const wallet2 = accounts.get("wallet_2")!;

// Mock asset contract (in real scenario, this would be sBTC or another SIP-010 token)
const assetContract = "asset";
const vaultContract = "vault";

describe("Vault Contract - SIP-010 Compliance", () => {
  describe("SIP-010 Token Functions", () => {
    it("should return the correct token name", () => {
      const { result } = simnet.callReadOnlyFn(
        vaultContract,
        "get-name",
        [],
        deployer
      );
      expect(result).toBeOk(Cl.stringAscii("Vault Shares"));
    });

    it("should return the correct token symbol", () => {
      const { result } = simnet.callReadOnlyFn(
        vaultContract,
        "get-symbol",
        [],
        deployer
      );
      expect(result).toBeOk(Cl.stringAscii("vSHARE"));
    });

    it("should return the correct decimals", () => {
      const { result } = simnet.callReadOnlyFn(
        vaultContract,
        "get-decimals",
        [],
        deployer
      );
      expect(result).toBeOk(Cl.uint(8));
    });

    it("should return zero balance for new user", () => {
      const { result } = simnet.callReadOnlyFn(
        vaultContract,
        "get-balance",
        [Cl.principal(wallet1)],
        deployer
      );
      expect(result).toBeOk(Cl.uint(0));
    });

    it("should return zero total supply initially", () => {
      const { result } = simnet.callReadOnlyFn(
        vaultContract,
        "get-total-supply",
        [],
        deployer
      );
      expect(result).toBeOk(Cl.uint(0));
    });

    it("should return token URI", () => {
      const { result } = simnet.callReadOnlyFn(
        vaultContract,
        "get-token-uri",
        [],
        deployer
      );
      expect(result).toBeOk(Cl.none());
    });

    it("should transfer shares between users", () => {
      // First, we need to deposit to get shares (tested later)
      // This test will be completed after deposit functionality
    });
  });

  describe("ERC-4626 Vault - Deposit Function", () => {
    it("should deposit assets and mint shares", () => {
      const depositAmount = 1000n;
      const minShares = 1000n;

      const { result } = simnet.callPublicFn(
        vaultContract,
        "deposit",
        [
          Cl.uint(depositAmount),
          Cl.principal(wallet1),
          Cl.uint(minShares),
        ],
        wallet1
      );

      expect(result).toBeOk(Cl.uint(1000));
    });

    it("should fail deposit if min-shares requirement not met", () => {
      const depositAmount = 1000n;
      const minShares = 2000n; // More than what would be minted

      const { result } = simnet.callPublicFn(
        vaultContract,
        "deposit",
        [
          Cl.uint(depositAmount),
          Cl.principal(wallet1),
          Cl.uint(minShares),
        ],
        wallet1
      );

      expect(result).toBeErr(Cl.uint(104)); // err-slippage
    });

    it("should fail deposit with zero amount", () => {
      const { result } = simnet.callPublicFn(
        vaultContract,
        "deposit",
        [Cl.uint(0), Cl.principal(wallet1), Cl.uint(0)],
        wallet1
      );

      expect(result).toBeErr(Cl.uint(102)); // err-zero-amount
    });

    it("should update total assets after deposit", () => {
      const depositAmount = 1000n;

      simnet.callPublicFn(
        vaultContract,
        "deposit",
        [Cl.uint(depositAmount), Cl.principal(wallet1), Cl.uint(0)],
        wallet1
      );

      const { result } = simnet.callReadOnlyFn(
        vaultContract,
        "total-assets",
        [],
        deployer
      );

      expect(result).toBeOk(Cl.uint(1000));
    });
  });

  describe("ERC-4626 Vault - Mint Function", () => {
    it("should mint shares and pull required assets", () => {
      const sharesToMint = 1000n;
      const maxAssets = 1000n;

      const { result } = simnet.callPublicFn(
        vaultContract,
        "mint",
        [
          Cl.uint(sharesToMint),
          Cl.principal(wallet1),
          Cl.uint(maxAssets),
        ],
        wallet1
      );

      expect(result).toBeOk(Cl.uint(1000)); // Returns assets deposited
    });

    it("should fail mint if max-assets exceeded", () => {
      const sharesToMint = 1000n;
      const maxAssets = 500n; // Less than required

      const { result } = simnet.callPublicFn(
        vaultContract,
        "mint",
        [
          Cl.uint(sharesToMint),
          Cl.principal(wallet1),
          Cl.uint(maxAssets),
        ],
        wallet1
      );

      expect(result).toBeErr(Cl.uint(104)); // err-slippage
    });

    it("should fail mint with zero shares", () => {
      const { result } = simnet.callPublicFn(
        vaultContract,
        "mint",
        [Cl.uint(0), Cl.principal(wallet1), Cl.uint(1000)],
        wallet1
      );

      expect(result).toBeErr(Cl.uint(102)); // err-zero-amount
    });
  });

  describe("ERC-4626 Vault - Withdraw Function", () => {
    beforeEach(() => {
      // Deposit some assets first
      simnet.callPublicFn(
        vaultContract,
        "deposit",
        [Cl.uint(1000), Cl.principal(wallet1), Cl.uint(0)],
        wallet1
      );
    });

    it("should withdraw assets and burn shares", () => {
      const withdrawAmount = 500n;

      const { result } = simnet.callPublicFn(
        vaultContract,
        "withdraw",
        [
          Cl.uint(withdrawAmount),
          Cl.principal(wallet1),
          Cl.principal(wallet1),
          Cl.uint(1000), // max-shares
        ],
        wallet1
      );

      expect(result).toBeOk(Cl.uint(500)); // Returns shares burned
    });

    it("should fail withdraw if max-shares exceeded", () => {
      const withdrawAmount = 500n;

      const { result } = simnet.callPublicFn(
        vaultContract,
        "withdraw",
        [
          Cl.uint(withdrawAmount),
          Cl.principal(wallet1),
          Cl.principal(wallet1),
          Cl.uint(100), // max-shares too low
        ],
        wallet1
      );

      expect(result).toBeErr(Cl.uint(104)); // err-slippage
    });

    it("should fail withdraw with insufficient balance", () => {
      const { result } = simnet.callPublicFn(
        vaultContract,
        "withdraw",
        [
          Cl.uint(2000), // More than deposited
          Cl.principal(wallet1),
          Cl.principal(wallet1),
          Cl.uint(5000),
        ],
        wallet1
      );

      expect(result).toBeErr(Cl.uint(103)); // err-insufficient-balance
    });

    it("should allow withdrawal on behalf of owner with approval", () => {
      // wallet2 withdraws on behalf of wallet1 (requires approval mechanism)
      const withdrawAmount = 500n;

      const { result } = simnet.callPublicFn(
        vaultContract,
        "withdraw",
        [
          Cl.uint(withdrawAmount),
          Cl.principal(wallet2), // receiver
          Cl.principal(wallet1), // owner
          Cl.uint(1000),
        ],
        wallet2
      );

      // Should fail without approval
      expect(result).toBeErr(Cl.uint(101)); // err-not-authorized
    });
  });

  describe("ERC-4626 Vault - Redeem Function", () => {
    beforeEach(() => {
      // Deposit to get shares
      simnet.callPublicFn(
        vaultContract,
        "deposit",
        [Cl.uint(1000), Cl.principal(wallet1), Cl.uint(0)],
        wallet1
      );
    });

    it("should redeem shares for assets", () => {
      const sharesToRedeem = 500n;

      const { result } = simnet.callPublicFn(
        vaultContract,
        "redeem",
        [
          Cl.uint(sharesToRedeem),
          Cl.principal(wallet1),
          Cl.principal(wallet1),
          Cl.uint(0), // min-assets
        ],
        wallet1
      );

      expect(result).toBeOk(Cl.uint(500)); // Returns assets received
    });

    it("should fail redeem if min-assets not met", () => {
      const sharesToRedeem = 500n;

      const { result } = simnet.callPublicFn(
        vaultContract,
        "redeem",
        [
          Cl.uint(sharesToRedeem),
          Cl.principal(wallet1),
          Cl.principal(wallet1),
          Cl.uint(1000), // min-assets too high
        ],
        wallet1
      );

      expect(result).toBeErr(Cl.uint(104)); // err-slippage
    });

    it("should fail redeem with insufficient shares", () => {
      const { result } = simnet.callPublicFn(
        vaultContract,
        "redeem",
        [
          Cl.uint(2000), // More than owned
          Cl.principal(wallet1),
          Cl.principal(wallet1),
          Cl.uint(0),
        ],
        wallet1
      );

      expect(result).toBeErr(Cl.uint(103)); // err-insufficient-balance
    });
  });

  describe("ERC-4626 Vault - Conversion Functions", () => {
    beforeEach(() => {
      // Deposit to establish exchange rate
      simnet.callPublicFn(
        vaultContract,
        "deposit",
        [Cl.uint(1000), Cl.principal(wallet1), Cl.uint(0)],
        wallet1
      );
    });

    it("should convert assets to shares correctly", () => {
      const assets = 100n;

      const { result } = simnet.callReadOnlyFn(
        vaultContract,
        "convert-to-shares",
        [Cl.uint(assets)],
        deployer
      );

      expect(result).toBeOk(Cl.uint(100));
    });

    it("should convert shares to assets correctly", () => {
      const shares = 100n;

      const { result } = simnet.callReadOnlyFn(
        vaultContract,
        "convert-to-assets",
        [Cl.uint(shares)],
        deployer
      );

      expect(result).toBeOk(Cl.uint(100));
    });

    it("should handle rounding correctly when converting", () => {
      // Test edge case with rounding
      const assets = 333n;

      const { result } = simnet.callReadOnlyFn(
        vaultContract,
        "convert-to-shares",
        [Cl.uint(assets)],
        deployer
      );

      // Check that result is ok - value should be 333 (1:1 ratio after deposit)
      expect(result).toBeOk(Cl.uint(333));
    });
  });

  describe("ERC-4626 Vault - Preview Functions", () => {
    beforeEach(() => {
      // Establish initial state
      simnet.callPublicFn(
        vaultContract,
        "deposit",
        [Cl.uint(1000), Cl.principal(wallet1), Cl.uint(0)],
        wallet1
      );
    });

    it("should preview deposit correctly", () => {
      const assets = 100n;

      const { result } = simnet.callReadOnlyFn(
        vaultContract,
        "preview-deposit",
        [Cl.uint(assets)],
        deployer
      );

      expect(result).toBeOk(Cl.uint(100));
    });

    it("should preview mint correctly", () => {
      const shares = 100n;

      const { result } = simnet.callReadOnlyFn(
        vaultContract,
        "preview-mint",
        [Cl.uint(shares)],
        deployer
      );

      expect(result).toBeOk(Cl.uint(100));
    });

    it("should preview withdraw correctly", () => {
      const assets = 100n;

      const { result } = simnet.callReadOnlyFn(
        vaultContract,
        "preview-withdraw",
        [Cl.uint(assets)],
        deployer
      );

      expect(result).toBeOk(Cl.uint(100));
    });

    it("should preview redeem correctly", () => {
      const shares = 100n;

      const { result } = simnet.callReadOnlyFn(
        vaultContract,
        "preview-redeem",
        [Cl.uint(shares)],
        deployer
      );

      expect(result).toBeOk(Cl.uint(100));
    });
  });

  describe("ERC-4626 Vault - Max Functions", () => {
    beforeEach(() => {
      simnet.callPublicFn(
        vaultContract,
        "deposit",
        [Cl.uint(1000), Cl.principal(wallet1), Cl.uint(0)],
        wallet1
      );
    });

    it("should return max deposit amount", () => {
      const { result } = simnet.callReadOnlyFn(
        vaultContract,
        "max-deposit",
        [Cl.principal(wallet1)],
        deployer
      );

      // Check that result is ok with max uint
      expect(result).toBeOk(Cl.uint(340282366920938463463374607431768211455n));
    });

    it("should return max mint amount", () => {
      const { result } = simnet.callReadOnlyFn(
        vaultContract,
        "max-mint",
        [Cl.principal(wallet1)],
        deployer
      );

      // Check that result is ok with max uint
      expect(result).toBeOk(Cl.uint(340282366920938463463374607431768211455n));
    });

    it("should return max withdraw amount", () => {
      const { result } = simnet.callReadOnlyFn(
        vaultContract,
        "max-withdraw",
        [Cl.principal(wallet1)],
        deployer
      );

      expect(result).toBeOk(Cl.uint(1000));
    });

    it("should return max redeem amount", () => {
      const { result } = simnet.callReadOnlyFn(
        vaultContract,
        "max-redeem",
        [Cl.principal(wallet1)],
        deployer
      );

      expect(result).toBeOk(Cl.uint(1000));
    });
  });

  describe("Vault Integration Tests", () => {
    it("should handle multiple deposits and maintain correct state", () => {
      // First deposit
      simnet.callPublicFn(
        vaultContract,
        "deposit",
        [Cl.uint(1000), Cl.principal(wallet1), Cl.uint(0)],
        wallet1
      );

      // Second deposit
      simnet.callPublicFn(
        vaultContract,
        "deposit",
        [Cl.uint(500), Cl.principal(wallet2), Cl.uint(0)],
        wallet2
      );

      // Check total assets
      const { result: totalAssets } = simnet.callReadOnlyFn(
        vaultContract,
        "total-assets",
        [],
        deployer
      );
      expect(totalAssets).toBeOk(Cl.uint(1500));

      // Check total supply
      const { result: totalSupply } = simnet.callReadOnlyFn(
        vaultContract,
        "get-total-supply",
        [],
        deployer
      );
      expect(totalSupply).toBeOk(Cl.uint(1500));
    });

    it("should handle deposit -> withdraw cycle correctly", () => {
      // Deposit
      simnet.callPublicFn(
        vaultContract,
        "deposit",
        [Cl.uint(1000), Cl.principal(wallet1), Cl.uint(0)],
        wallet1
      );

      // Withdraw
      simnet.callPublicFn(
        vaultContract,
        "withdraw",
        [Cl.uint(1000), Cl.principal(wallet1), Cl.principal(wallet1), Cl.uint(1000)],
        wallet1
      );

      // Check balance is zero
      const { result } = simnet.callReadOnlyFn(
        vaultContract,
        "get-balance",
        [Cl.principal(wallet1)],
        deployer
      );
      expect(result).toBeOk(Cl.uint(0));

      // Check total assets is zero
      const { result: totalAssets } = simnet.callReadOnlyFn(
        vaultContract,
        "total-assets",
        [],
        deployer
      );
      expect(totalAssets).toBeOk(Cl.uint(0));
    });

    it("should handle mint -> redeem cycle correctly", () => {
      // Mint shares
      simnet.callPublicFn(
        vaultContract,
        "mint",
        [Cl.uint(1000), Cl.principal(wallet1), Cl.uint(1000)],
        wallet1
      );

      // Redeem shares
      simnet.callPublicFn(
        vaultContract,
        "redeem",
        [Cl.uint(1000), Cl.principal(wallet1), Cl.principal(wallet1), Cl.uint(0)],
        wallet1
      );

      // Check balance is zero
      const { result } = simnet.callReadOnlyFn(
        vaultContract,
        "get-balance",
        [Cl.principal(wallet1)],
        deployer
      );
      expect(result).toBeOk(Cl.uint(0));
    });
  });
});
