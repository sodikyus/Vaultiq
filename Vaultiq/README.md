# Vaultiq Smart Contract

A secure time-locked vault system built on the Stacks blockchain that allows users to lock STX tokens and receive tradeable VaultGuard Certificates (VGC) representing their deposits.

## Overview

Vaultiq enables users to create digital vaults where they can securely lock STX tokens for a specified duration. Upon deposit, users receive VaultGuard Certificates (fungible tokens) equivalent to their deposit amount. These certificates can be transferred or traded, and must be burned when withdrawing the locked STX.

## Features

- **Time-Locked Vaults**: Secure STX tokens for a minimum duration of 144 blocks (~1 day)
- **Certificate System**: Receive fungible VGC tokens representing vault deposits
- **Multiple Vaults**: Each user can create up to 100 vaults
- **Tradeable Certificates**: VGC tokens can be transferred between users
- **Admin Override**: Emergency withdrawal capability for the contract administrator
- **Transparent Tracking**: Query vault status, unlock times, and certificate balances

## Constants

| Constant | Value | Description |
|----------|-------|-------------|
| `MIN_VAULT_DURATION` | 144 blocks | Minimum vault lock period (~1 day) |
| `ERR_NOT_AUTHORIZED` | u200 | Unauthorized access attempt |
| `ERR_NOT_ENOUGH_FUNDS` | u201 | Insufficient balance |
| `ERR_VAULT_NOT_EXISTS` | u202 | Vault does not exist |
| `ERR_VAULT_SEALED` | u203 | Vault is still locked |
| `ERR_ZERO_AMOUNT` | u204 | Invalid zero amount |
| `ERR_SHORT_DURATION` | u205 | Duration below minimum |
| `ERR_VAULT_OPENED` | u206 | Vault already withdrawn |

## Core Functions

### Creating a Vault

```clarity
(secure-and-certify (deposit-amount uint) (vault-duration uint))
```

**Parameters:**
- `deposit-amount`: Amount of STX to lock (in micro-STX)
- `vault-duration`: Lock duration in blocks (minimum 144)

**Returns:** `{ vault-num: uint, opens-at: uint }`

**Example:**
```clarity
;; Lock 1000 STX for 1000 blocks
(contract-call? .vaultguard secure-and-certify u1000000000 u1000)
```

**Process:**
1. Validates amount and duration
2. Transfers STX from user to contract
3. Mints VGC certificates to user
4. Creates vault record with unlock time
5. Registers vault number for tracking

### Withdrawing from a Vault

```clarity
(withdraw-and-redeem (vault-num uint))
```

**Parameters:**
- `vault-num`: The vault identifier to withdraw from

**Returns:** Amount withdrawn (uint)

**Requirements:**
- Vault must have reached its unlock time
- User must hold certificates equal to vault amount
- Vault must not have been withdrawn already

**Example:**
```clarity
;; Withdraw from vault #1
(contract-call? .vaultguard withdraw-and-redeem u1)
```

**Process:**
1. Verifies vault exists and unlock time has passed
2. Checks user holds sufficient certificates
3. Burns the certificates
4. Returns STX to user
5. Marks vault as opened

### Transferring Certificates

```clarity
(send-certificates (quantity uint) (sender principal) (recipient principal) (note (optional (buff 34))))
```

**Parameters:**
- `quantity`: Amount of VGC to transfer
- `sender`: Certificate holder address
- `recipient`: Destination address
- `note`: Optional transfer memo

**Authorization:** Sender must be tx-sender or ADMIN

**Example:**
```clarity
;; Transfer 500 VGC certificates
(contract-call? .vaultguard send-certificates u500000000 tx-sender 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7 none)
```

### Admin Emergency Release

```clarity
(admin-release (owner principal) (vault-num uint))
```

**Parameters:**
- `owner`: Vault owner's principal
- `vault-num`: Vault to release

**Authorization:** ADMIN only

**Use Case:** Emergency situations requiring early vault release

## Read-Only Functions

### Query Vault Details

```clarity
(get-vault-details (owner principal) (vault-num uint))
```

Returns vault information:
- `secured-amount`: Locked STX amount
- `sealed-at`: Block height when vault was created
- `opens-at`: Block height when vault unlocks
- `is-opened`: Withdrawal status

### Check Vault Readiness

```clarity
(is-vault-ready (owner principal) (vault-num uint))
```

Returns `true` if vault can be withdrawn (unlocked and not yet opened).

### Get Owner's Vaults

```clarity
(get-owner-vaults (owner principal))
```

Returns list of all vault numbers for a given owner (max 100).

### Certificate Information

```clarity
(get-certificate-title)        ;; Returns "VaultGuard Certificate"
(get-certificate-code)          ;; Returns "VGC"
(get-decimal-precision)         ;; Returns u6
(get-certificates-issued)       ;; Returns total supply
(get-certificate-balance (holder principal))  ;; Returns holder's balance
```

### Blockchain Information

```clarity
(get-current-height)   ;; Returns current block height
(get-vault-sequence)   ;; Returns total vaults created
```

## Data Structures

### Vault Record

```clarity
{
  secured-amount: uint,    ;; Amount of STX locked
  sealed-at: uint,         ;; Block when vault created
  opens-at: uint,          ;; Block when vault unlocks
  is-opened: bool          ;; Withdrawal status
}
```

### Owner Vault Tracking

```clarity
{
  vault-numbers: (list 100 uint)  ;; List of vault IDs
}
```

## Usage Examples

### Complete Workflow

```clarity
;; 1. Create a vault with 5000 STX locked for 500 blocks
(contract-call? .vaultguard secure-and-certify u5000000000 u500)
;; Returns: (ok { vault-num: u1, opens-at: u1500 })

;; 2. Check vault status
(contract-call? .vaultguard get-vault-details tx-sender u1)
;; Returns vault information

;; 3. Check if ready to withdraw
(contract-call? .vaultguard is-vault-ready tx-sender u1)
;; Returns: true/false

;; 4. Check certificate balance
(contract-call? .vaultguard get-certificate-balance tx-sender)
;; Returns: (ok u5000000000)

;; 5. Withdraw when vault unlocks
(contract-call? .vaultguard withdraw-and-redeem u1)
;; Returns: (ok u5000000000)
```

### Trading Certificates

```clarity
;; User A creates vault and receives certificates
(contract-call? .vaultguard secure-and-certify u10000000000 u1000)

;; User A transfers certificates to User B
(contract-call? .vaultguard send-certificates 
  u5000000000 
  tx-sender 
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7 
  none)

;; User B can now withdraw (when unlocked) if they hold certificates
```

## Security Considerations

### Safety Features

1. **Minimum Duration**: Prevents instant withdrawal attacks
2. **Certificate Requirement**: Must hold certificates to withdraw
3. **Single Withdrawal**: Vaults can only be withdrawn once
4. **Balance Checks**: Validates sufficient funds before operations
5. **Owner Verification**: Only vault owner can withdraw (with certificates)

### Potential Risks

1. **Certificate Loss**: If certificates are lost/burned, STX remains locked
2. **Certificate Trading**: Vault ownership effectively transfers with certificates
3. **Admin Power**: Admin can force early withdrawal
4. **Time Lock**: No early withdrawal without admin intervention

## Best Practices

1. **Backup Vault Numbers**: Keep track of your vault IDs
2. **Secure Certificates**: Protect your VGC tokens like STX
3. **Verify Unlock Time**: Check `opens-at` before expecting withdrawal
4. **Test Small Amounts**: Start with small deposits to understand the system
5. **Monitor Block Height**: Track blockchain progress relative to unlock times

## Technical Details

- **Blockchain**: Stacks
- **Language**: Clarity
- **Token Standard**: Fungible Token (SIP-010 compatible structure)
- **Precision**: 6 decimals
- **Max Vaults per User**: 100

## Error Handling

All functions return either `(ok ...)` for success or `(err ...)` for failures. Always check return values:

```clarity
(match (contract-call? .vaultguard secure-and-certify u1000000000 u500)
  success (print "Vault created successfully")
  error (print "Failed to create vault")
)
```