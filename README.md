# SigFlow

A reputation scoring system for multisig signers on the Stacks blockchain. SigFlow evaluates signers based on reliability and responsiveness, issuing fungible reputation tokens used for decentralized key management.

## Overview

SigFlow addresses a critical challenge in multisig wallet management: identifying trustworthy and responsive signers. The system tracks signer behavior over time, rewarding reliable participants with reputation tokens and penalizing those who miss signatures. This reputation data enables better decision-making when forming multisig groups for key management.

## Features

### Reputation Scoring System
- Dynamic score calculation based on signer performance (0-100 scale)
- Response time tracking with tiered scoring bonuses
- Automatic score penalties for missed signatures
- Peer-to-peer rating system with weighted influence

### Fungible Reputation Token
- Native `sigflow-reputation` token on Stacks
- Tokens awarded for successful signatures and good performance
- Initial allocation of 100 tokens upon registration
- Transferable between accounts

### Multisig Group Management
- Create and manage multisig groups with customizable parameters
- Reputation threshold requirements for group participation
- Role-based membership (admin, member)
- Minimum signer requirements per group

### Anti-Spam Mechanisms
- Rating cooldown period (144 blocks, approximately 24 hours)
- Rating weight based on rater's reputation score
- Self-rating prevention

## Technical Specifications

| Property | Value |
|----------|-------|
| Blockchain | Stacks |
| Language | Clarity |
| Clarity Version | 3 |
| Token Type | Fungible (SIP-010 compatible minting) |
| Initial Score | 50 |
| Score Range | 0-100 |
| Rating Cooldown | 144 blocks |
| Initial Token Grant | 100 SIGFLOW |

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller lacks required permissions |
| u101 | ERR-SIGNER-NOT-FOUND | Signer not registered in system |
| u102 | ERR-ALREADY-REGISTERED | Signer already has an account |
| u103 | ERR-INVALID-SCORE | Score value out of valid range |
| u104 | ERR-INVALID-AMOUNT | Invalid amount specified |
| u105 | ERR-SELF-RATING | Cannot rate yourself |
| u106 | ERR-NOT-REGISTERED | Caller must be registered |
| u107 | ERR-COOLDOWN-ACTIVE | Must wait before rating again |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.0 or higher
- [Stacks CLI](https://github.com/stacks-network/stacks.js) (for deployment)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/sigflow.git
cd sigflow
```

2. Install dependencies and verify setup:
```bash
cd SigFlow_contract
clarinet check
```

3. Run tests:
```bash
clarinet test
```

4. Start local development console:
```bash
clarinet console
```

## Usage Examples

### Register as a Signer

```clarity
;; Register your address in the SigFlow system
(contract-call? .SigFlow register-signer)
;; Returns: (ok true)
;; Grants: 100 reputation tokens, initial score of 50
```

### Record Signature Events (Admin Only)

```clarity
;; Record a successful signature with response time
(contract-call? .SigFlow record-signature 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM u15)
;; Returns: (ok <new-score>)

;; Record a missed signature
(contract-call? .SigFlow record-missed-signature 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
;; Returns: (ok <new-score>)
```

### Rate Other Signers

```clarity
;; Rate a signer (1-10 scale, >5 is positive)
(contract-call? .SigFlow rate-signer 'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG u8)
;; Returns: (ok <new-score>)
```

### Create and Join Multisig Groups

```clarity
;; Create a new multisig group requiring 3 signers
(contract-call? .SigFlow create-multisig-group "Treasury Management" u3)
;; Returns: (ok <group-id>)

;; Join an existing group
(contract-call? .SigFlow join-group u1)
;; Returns: (ok true)
```

### Query Signer Information

```clarity
;; Get signer profile
(contract-call? .SigFlow get-signer 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)

;; Get signer score
(contract-call? .SigFlow get-signer-score 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)

;; Get reliability percentage
(contract-call? .SigFlow get-reliability 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)

;; Check key management eligibility
(contract-call? .SigFlow is-eligible-for-key-management 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

### Transfer Reputation Tokens

```clarity
;; Transfer reputation tokens to another address
(contract-call? .SigFlow transfer-reputation u50 'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG)
;; Returns: (ok true)
```

## Contract Functions Documentation

### Public Functions

#### `register-signer`
Registers the caller as a new signer in the system.
- **Parameters:** None
- **Returns:** `(ok true)` on success
- **Effects:** Creates signer profile, mints 100 reputation tokens

#### `record-signature (signer principal) (response-time uint)`
Records a successful signature event for a signer.
- **Access:** Contract owner only
- **Parameters:**
  - `signer`: Address of the signer
  - `response-time`: Time taken to sign (lower is better)
- **Returns:** `(ok uint)` - new score
- **Effects:** Updates stats, adjusts score, mints bonus tokens

#### `record-missed-signature (signer principal)`
Records a missed signature event, applying a penalty.
- **Access:** Contract owner only
- **Parameters:**
  - `signer`: Address of the signer who missed
- **Returns:** `(ok uint)` - new score
- **Effects:** Deducts 5 points from score (minimum 0)

#### `rate-signer (signer principal) (rating uint)`
Submit a peer rating for another signer.
- **Access:** Registered signers only
- **Parameters:**
  - `signer`: Address to rate
  - `rating`: Score from 1-10 (>5 is positive)
- **Returns:** `(ok uint)` - updated score
- **Restrictions:** 144-block cooldown, no self-rating

#### `create-multisig-group (name string-ascii) (min-signers uint)`
Creates a new multisig group for key management.
- **Parameters:**
  - `name`: Group name (max 64 characters)
  - `min-signers`: Minimum required signers
- **Returns:** `(ok uint)` - group ID
- **Restrictions:** Requires minimum reputation threshold

#### `join-group (group-id uint)`
Join an existing multisig group.
- **Parameters:**
  - `group-id`: ID of group to join
- **Returns:** `(ok true)`
- **Restrictions:** Requires minimum reputation threshold

#### `transfer-reputation (amount uint) (recipient principal)`
Transfer reputation tokens to another address.
- **Parameters:**
  - `amount`: Number of tokens to transfer
  - `recipient`: Destination address
- **Returns:** `(ok true)`

#### `deactivate-account` / `reactivate-account`
Toggle account active status.
- **Returns:** `(ok true)`

#### `set-min-reputation-threshold (new-threshold uint)`
Update the minimum reputation required for key management eligibility.
- **Access:** Contract owner only
- **Parameters:**
  - `new-threshold`: New threshold value (0-100)
- **Returns:** `(ok true)`

### Read-Only Functions

| Function | Description | Returns |
|----------|-------------|---------|
| `get-signer (principal)` | Full signer profile | Optional tuple |
| `get-signer-score (principal)` | Current reputation score | `(ok uint)` |
| `get-reliability (principal)` | Success percentage | `(ok uint)` |
| `is-eligible-for-key-management (principal)` | Eligibility check | `(ok bool)` |
| `get-total-signers` | Total registered signers | `(ok uint)` |
| `get-reputation-balance (principal)` | Token balance | `(ok uint)` |
| `get-total-reputation-supply` | Total token supply | `(ok uint)` |
| `get-multisig-group (uint)` | Group details | Optional tuple |
| `is-group-member (uint) (principal)` | Membership check | bool |
| `get-group-member (uint) (principal)` | Member details | Optional tuple |
| `get-min-reputation-threshold` | Current threshold | `(ok uint)` |
| `get-rating-history (principal) (principal)` | Rating record | Optional tuple |

## Deployment Guide

### Local Development

1. Start a local Clarinet console:
```bash
clarinet console
```

2. Deploy and interact with the contract in the REPL environment.

### Testnet Deployment

1. Configure your deployment wallet in `settings/Testnet.toml`

2. Deploy to testnet:
```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

### Mainnet Deployment

1. Configure mainnet settings in `settings/Mainnet.toml`

2. Generate and review deployment plan:
```bash
clarinet deployments generate --mainnet
```

3. Apply deployment (requires STX for transaction fees):
```bash
clarinet deployments apply --mainnet
```

### Post-Deployment

After deployment, the deploying wallet becomes the contract owner with exclusive access to:
- Record signature events
- Record missed signatures
- Update reputation threshold

Consider implementing a governance mechanism or multi-owner pattern for production use.

## Security Notes

### Access Control
- Signature recording functions are restricted to the contract owner
- Consider implementing a DAO or multi-sig governance for owner functions
- Transfer ownership functionality is not included by default

### Rating System Considerations
- Rating weight scales with rater reputation (max weight at score 100)
- 144-block cooldown prevents rapid-fire rating manipulation
- Peer ratings can adjust scores by maximum of 3 points per rating

### Token Economics
- Reputation tokens are inflationary (minted on registration and good performance)
- No burning mechanism implemented
- Consider token caps for production deployment

### Known Limitations
- No mechanism to remove or ban malicious signers
- Group membership cannot be revoked
- No upgrade path for contract logic
- Rating history is permanent and cannot be cleared

### Best Practices
- Audit the contract before mainnet deployment
- Implement monitoring for unusual scoring patterns
- Consider implementing time-locks for admin functions
- Back up deployer wallet credentials securely

## Data Structures

### Signer Profile
```clarity
{
    score: uint,                    ;; Current reputation score (0-100)
    total-signatures: uint,         ;; Total signature requests
    successful-signatures: uint,    ;; Successful completions
    missed-signatures: uint,        ;; Missed opportunities
    average-response-time: uint,    ;; Rolling average response time
    registered-at: uint,            ;; Registration block height
    last-activity: uint,            ;; Last action block height
    is-active: bool                 ;; Account status
}
```

### Multisig Group
```clarity
{
    name: (string-ascii 64),        ;; Group identifier
    creator: principal,             ;; Group creator address
    min-signers: uint,              ;; Minimum required signers
    created-at: uint                ;; Creation block height
}
```

## License

[Add your license here]

## Contributing

[Add contribution guidelines here]
