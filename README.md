# CreditOracle

A decentralized lending protocol reputation oracle built on Stacks blockchain using Clarity smart contracts. CreditOracle tracks borrower creditworthiness, repayment history, and collateral management with on-chain score updates.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions](#contract-functions)
- [Deployment Guide](#deployment-guide)
- [Security Considerations](#security-considerations)
- [License](#license)

## Overview

CreditOracle provides a trustless, transparent credit scoring system for DeFi lending protocols on the Stacks blockchain. It enables lending protocols to assess borrower risk based on verifiable on-chain repayment history, collateral management behavior, and historical loan performance.

The oracle maintains comprehensive borrower profiles that track:
- Credit scores (300-850 range, similar to traditional FICO scoring)
- Loan history and repayment patterns
- Default and liquidation events
- Collateral deposit history

## Features

### Credit Score Management
- Dynamic credit scoring with range of 300 (minimum) to 850 (maximum)
- New borrowers start with a default score of 500
- Automatic score adjustments based on loan performance
- Credit tier classification: EXCELLENT, GOOD, FAIR, POOR, VERY_POOR

### Loan Tracking
- Full loan lifecycle management (active, repaid, defaulted, liquidated)
- Collateral ratio calculations
- Interest rate tracking
- Due date monitoring with overdue detection
- Support for partial and full repayments

### Score Adjustment Weights
| Event | Score Impact |
|-------|-------------|
| Successful Repayment | +10 points |
| On-Time Payment Bonus | +5 points |
| Late Payment Penalty | -15 points |
| Loan Default | -50 points |
| Liquidation | -30 points |

### Access Control
- Contract owner administrative privileges
- Authorized oracle whitelist for score updates
- Lending protocol whitelist for loan recording
- Borrower profile activation/deactivation

## Technical Specifications

| Specification | Value |
|--------------|-------|
| Blockchain | Stacks |
| Language | Clarity |
| Version | 1.0.0 |
| Min Credit Score | 300 |
| Max Credit Score | 850 |
| Default Credit Score | 500 |
| Max Loans per Borrower | 20 |

### Data Structures

**Borrower Profile:**
- `credit-score`: Current credit score (uint)
- `total-loans`: Number of loans taken
- `successful-repayments`: Count of fully repaid loans
- `defaults`: Number of defaulted loans
- `late-payments`: Count of late payments
- `total-borrowed`: Cumulative borrowed amount
- `total-repaid`: Cumulative repaid amount
- `total-collateral-deposited`: Total collateral provided
- `registration-block`: Block height at registration
- `last-activity-block`: Most recent activity block
- `is-active`: Profile active status

**Loan Record:**
- `borrower`: Borrower principal address
- `principal-amount`: Loan principal
- `collateral-amount`: Collateral deposited
- `collateral-ratio`: Collateral to principal ratio
- `interest-rate`: Loan interest rate
- `start-block`: Loan origination block
- `due-block`: Repayment due block
- `status`: Loan status (1=Active, 2=Repaid, 3=Defaulted, 4=Liquidated)
- `amount-repaid`: Total amount repaid
- `lending-protocol`: Protocol that issued the loan

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v1.0.0 or higher
- [Node.js](https://nodejs.org/) v16.0.0 or higher
- [Stacks CLI](https://docs.stacks.co/references/stacks-cli) (for mainnet deployment)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/CreditOracle.git
cd CreditOracle
```

2. Install dependencies:
```bash
cd CreditOracle_contract
npm install
```

3. Verify the installation:
```bash
clarinet check
```

4. Run tests:
```bash
clarinet test
```

## Usage Examples

### Registering a Borrower

```clarity
;; Contract owner or authorized oracle registers a new borrower
(contract-call? .CreditOracle register-borrower 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
;; Returns: (ok true)
```

### Recording a Loan

```clarity
;; Record a new loan with 1000 STX principal, 1500 STX collateral, 5% interest, 1000 blocks duration
(contract-call? .CreditOracle record-loan
    'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM  ;; borrower
    u1000000000                                   ;; principal (in micro-STX)
    u1500000000                                   ;; collateral
    u500                                          ;; interest rate (5.00%)
    u1000                                         ;; duration in blocks
)
;; Returns: (ok u1) - loan ID
```

### Recording a Repayment

```clarity
;; Record full repayment of loan ID 1
(contract-call? .CreditOracle record-repayment
    u1        ;; loan-id
    u1050000000  ;; amount (principal + interest)
    true      ;; is-full-repayment
)
;; Returns: (ok true)
```

### Querying Credit Score

```clarity
;; Get a borrower's credit score
(contract-call? .CreditOracle get-credit-score 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
;; Returns: (some u515) - score after successful repayment

;; Get credit tier
(contract-call? .CreditOracle get-borrower-tier 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
;; Returns: (some "POOR")
```

### Adding Authorized Oracles and Protocols

```clarity
;; Add an authorized oracle (owner only)
(contract-call? .CreditOracle add-oracle 'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG)

;; Add an authorized lending protocol (owner only)
(contract-call? .CreditOracle add-protocol 'ST2JHG361ZXG51QTKY2NQCVBPPRRE2KZB1HR05NNC)
```

## Contract Functions

### Public Functions

| Function | Parameters | Description |
|----------|-----------|-------------|
| `register-borrower` | `(borrower principal)` | Register a new borrower with default credit score |
| `record-loan` | `(borrower, principal-amount, collateral-amount, interest-rate, duration-blocks)` | Record a new loan for a borrower |
| `record-repayment` | `(loan-id, amount, is-full-repayment)` | Record a partial or full loan repayment |
| `record-default` | `(loan-id)` | Mark a loan as defaulted |
| `record-liquidation` | `(loan-id, liquidation-amount)` | Record collateral liquidation |
| `adjust-credit-score` | `(borrower, adjustment, is-positive)` | Manually adjust a borrower's credit score |
| `add-oracle` | `(oracle principal)` | Add an authorized oracle address |
| `remove-oracle` | `(oracle principal)` | Remove an authorized oracle address |
| `add-protocol` | `(protocol principal)` | Add an authorized lending protocol |
| `remove-protocol` | `(protocol principal)` | Remove an authorized lending protocol |
| `deactivate-borrower` | `(borrower principal)` | Deactivate a borrower profile |
| `reactivate-borrower` | `(borrower principal)` | Reactivate a borrower profile |

### Read-Only Functions

| Function | Parameters | Returns |
|----------|-----------|---------|
| `get-borrower-profile` | `(borrower principal)` | Full borrower profile data |
| `get-credit-score` | `(borrower principal)` | Borrower's credit score |
| `get-loan` | `(loan-id uint)` | Loan details |
| `get-borrower-loans` | `(borrower principal)` | List of borrower's loan IDs |
| `is-authorized-oracle` | `(oracle principal)` | Check if address is authorized oracle |
| `is-authorized-protocol` | `(protocol principal)` | Check if address is authorized protocol |
| `get-total-borrowers` | none | Total registered borrowers count |
| `get-total-loans` | none | Total loans recorded |
| `get-next-loan-id` | none | Next available loan ID |
| `get-credit-tier` | `(score uint)` | Credit tier string for given score |
| `get-borrower-tier` | `(borrower principal)` | Borrower's credit tier |
| `get-repayment-rate` | `(borrower principal)` | Borrower's repayment success rate |
| `is-loan-overdue` | `(loan-id uint)` | Check if loan is past due |
| `get-loan-status-string` | `(loan-id uint)` | Human-readable loan status |
| `get-contract-owner` | none | Contract owner address |

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller is not authorized for this action |
| u101 | ERR-BORROWER-NOT-FOUND | Borrower profile does not exist |
| u102 | ERR-INVALID-SCORE | Invalid credit score value |
| u103 | ERR-LOAN-NOT-FOUND | Loan ID does not exist |
| u104 | ERR-LOAN-ALREADY-EXISTS | Loan already exists |
| u105 | ERR-INVALID-AMOUNT | Invalid amount (must be > 0) |
| u106 | ERR-LOAN-NOT-ACTIVE | Loan is not in active status |
| u107 | ERR-ORACLE-NOT-AUTHORIZED | Oracle address not authorized |
| u108 | ERR-BORROWER-ALREADY-EXISTS | Borrower already registered |

## Deployment Guide

### Local Development (Devnet)

1. Start the Clarinet console:
```bash
cd CreditOracle_contract
clarinet console
```

2. Deploy and test interactively in the console.

### Testnet Deployment

1. Configure your testnet account in `settings/Devnet.toml`

2. Generate deployment plan:
```bash
clarinet deployments generate --testnet
```

3. Apply the deployment:
```bash
clarinet deployments apply --testnet
```

### Mainnet Deployment

1. Configure mainnet settings in `settings/Mainnet.toml`

2. Ensure you have sufficient STX for deployment costs

3. Generate and review deployment plan:
```bash
clarinet deployments generate --mainnet
```

4. Apply the deployment:
```bash
clarinet deployments apply --mainnet
```

5. Verify the contract on the Stacks Explorer

### Post-Deployment Setup

After deploying to mainnet:

1. Add trusted oracle addresses:
```clarity
(contract-call? .CreditOracle add-oracle 'SP_ORACLE_ADDRESS)
```

2. Whitelist lending protocols:
```clarity
(contract-call? .CreditOracle add-protocol 'SP_LENDING_PROTOCOL)
```

## Security Considerations

### Access Control
- Only the contract owner can add/remove oracles and protocols
- Oracles and authorized protocols can register borrowers and record loan events
- Score adjustments are restricted to owner and authorized oracles
- All sensitive functions include authorization checks

### Input Validation
- Loan principal amounts must be greater than zero
- Credit scores are bounded between 300-850
- Loan operations verify active loan status before modifications

### Best Practices for Integration
- Verify oracle addresses before trusting score data
- Implement rate limiting on oracle updates in your protocol
- Consider time-weighted scoring for more accurate risk assessment
- Monitor for unusual score manipulation patterns

### Known Limitations
- Maximum of 20 active loans per borrower
- No built-in oracle consensus mechanism (single oracle trust model)
- Credit score adjustments are immediate with no time decay
- No native support for cross-chain credit history

### Audit Status
This contract should undergo professional security audit before mainnet deployment with significant value at risk.

## License

This project is licensed under the MIT License. See the LICENSE file for details.
