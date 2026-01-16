# PeerReview

A peer-review governance smart contract for decentralized academic validation on the Stacks blockchain. This contract enables token-staked reviewer participation and paper acceptance voting with oracle verification.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions](#contract-functions)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)
- [License](#license)

## Overview

PeerReview implements a decentralized academic paper validation system where reviewers stake tokens to participate in the peer-review process. The system uses stake-weighted voting to determine paper acceptance, requiring a minimum number of reviewers and a threshold approval percentage. An oracle verification layer provides additional validation for accepted papers.

## Features

- **Token-Staked Reviewer System**: Reviewers must stake a minimum of 1,000 tokens to participate, ensuring economic alignment with quality reviews
- **Stake-Weighted Voting**: Voting power is proportional to staked tokens, incentivizing larger commitments to the platform
- **IPFS Integration**: Papers are stored off-chain with IPFS hashes recorded on-chain for immutability
- **Reputation Tracking**: Reviewer statistics including completed reviews and reputation scores are maintained on-chain
- **Time-Bounded Voting**: Voting periods are enforced via block height (~7 days at 10 min/block)
- **Oracle Verification**: Accepted papers can receive additional verification from a designated oracle
- **Self-Review Prevention**: Authors cannot review their own papers
- **Flexible Staking**: Reviewers can increase or withdraw stake while maintaining minimum requirements

## Technical Specifications

| Parameter | Value |
|-----------|-------|
| Blockchain | Stacks |
| Language | Clarity 3 |
| Minimum Reviewer Stake | 1,000 tokens |
| Minimum Reviewers for Acceptance | 3 |
| Voting Period | 1,008 blocks (~7 days) |
| Acceptance Threshold | 66% |
| Token Standard | Fungible Token (SIP-010 compatible) |

### Paper Status Codes

| Status | Code | Description |
|--------|------|-------------|
| Submitted | 0 | Initial submission state |
| Under Review | 1 | At least one reviewer assigned |
| Accepted | 2 | Passed voting threshold |
| Rejected | 3 | Failed to meet acceptance criteria |
| Oracle Verified | 4 | Verified by designated oracle |

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | err-owner-only | Caller is not contract owner |
| u101 | err-not-found | Resource not found |
| u102 | err-already-exists | Resource already exists |
| u103 | err-insufficient-stake | Stake amount below minimum |
| u104 | err-not-reviewer | Caller is not a registered reviewer |
| u105 | err-already-voted | Reviewer has already voted |
| u106 | err-voting-closed | Voting period has ended |
| u107 | err-voting-open | Voting period still active |
| u108 | err-unauthorized | Unauthorized action |
| u109 | err-invalid-status | Invalid paper status for operation |
| u110 | err-oracle-only | Only oracle can perform action |
| u111 | err-self-review | Cannot review own paper |
| u112 | err-transfer-failed | Token transfer failed |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) (v2.0 or higher)
- [Node.js](https://nodejs.org/) (v18 or higher) - for testing utilities
- [Git](https://git-scm.com/)

### Setup

1. Clone the repository:

```bash
git clone https://github.com/your-org/PeerReview.git
cd PeerReview
```

2. Navigate to the contract directory:

```bash
cd PeerReview_contract
```

3. Install dependencies and verify setup:

```bash
clarinet check
```

4. Run the test suite:

```bash
clarinet test
```

## Usage Examples

### Register as a Reviewer

To participate as a reviewer, you must stake a minimum of 1,000 review tokens:

```clarity
;; Stake 2000 tokens to become a reviewer
(contract-call? .PeerReview register-reviewer u2000)
```

### Submit a Paper for Review

Authors can submit papers by providing an IPFS hash and title:

```clarity
;; Submit a paper with IPFS hash and title
(contract-call? .PeerReview submit-paper
  "QmYwAPJzv5CZsnA625s3Xf2nemtYgPpHdWEz79ojWnPbdG"
  "Decentralized Consensus Mechanisms: A Survey")
```

### Assign Yourself as a Reviewer

Registered reviewers can assign themselves to review papers:

```clarity
;; Assign yourself to review paper ID 0
(contract-call? .PeerReview assign-reviewer u0)
```

### Submit a Review

After reviewing a paper, submit your review hash:

```clarity
;; Submit review for paper ID 0
(contract-call? .PeerReview submit-review u0
  "QmReviewHashXyz123456789abcdefghijklmnopqrstuvwx")
```

### Vote on Paper Acceptance

Reviewers who have submitted reviews can vote:

```clarity
;; Vote to accept paper ID 0
(contract-call? .PeerReview vote-on-paper u0 true)

;; Vote to reject paper ID 0
(contract-call? .PeerReview vote-on-paper u0 false)
```

### Finalize Paper Status

After the voting period ends, anyone can finalize the paper status:

```clarity
;; Finalize paper ID 0 after voting period
(contract-call? .PeerReview finalize-paper u0)
```

### Query Paper Information

```clarity
;; Get paper details
(contract-call? .PeerReview get-paper u0)

;; Check if voting is still open
(contract-call? .PeerReview is-voting-open u0)

;; Get approval percentage
(contract-call? .PeerReview get-approval-percentage u0)
```

## Contract Functions

### Public Functions

#### Token Management

| Function | Parameters | Description |
|----------|------------|-------------|
| `mint-tokens` | `recipient: principal, amount: uint` | Mint tokens (owner only) |

#### Reviewer Management

| Function | Parameters | Description |
|----------|------------|-------------|
| `register-reviewer` | `stake-amount: uint` | Register as reviewer by staking tokens |
| `increase-stake` | `additional-amount: uint` | Add more tokens to existing stake |
| `withdraw-stake` | `amount: uint` | Withdraw tokens while maintaining minimum |
| `deactivate-reviewer` | - | Deactivate reviewer status |
| `reactivate-reviewer` | - | Reactivate reviewer status |

#### Paper Management

| Function | Parameters | Description |
|----------|------------|-------------|
| `submit-paper` | `ipfs-hash: string-ascii 64, title: string-ascii 256` | Submit paper for review |
| `assign-reviewer` | `paper-id: uint` | Assign self as reviewer to paper |
| `submit-review` | `paper-id: uint, review-hash: string-ascii 64` | Submit review for assigned paper |
| `vote-on-paper` | `paper-id: uint, accept: bool` | Vote on paper acceptance |
| `finalize-paper` | `paper-id: uint` | Finalize paper status after voting |

#### Oracle Functions

| Function | Parameters | Description |
|----------|------------|-------------|
| `oracle-verify-paper` | `paper-id: uint` | Verify accepted paper (oracle only) |
| `set-oracle` | `new-oracle: principal` | Set oracle address (owner only) |

### Read-Only Functions

| Function | Parameters | Returns | Description |
|----------|------------|---------|-------------|
| `get-paper` | `paper-id: uint` | `optional tuple` | Get paper details |
| `get-reviewer` | `reviewer: principal` | `optional tuple` | Get reviewer details |
| `get-vote` | `paper-id: uint, reviewer: principal` | `optional tuple` | Get vote details |
| `get-paper-assignment` | `paper-id: uint, reviewer: principal` | `optional tuple` | Get reviewer assignment |
| `get-paper-count` | - | `uint` | Get total papers submitted |
| `get-paper-reviewer-count` | `paper-id: uint` | `uint` | Get reviewer count for paper |
| `get-total-staked` | - | `uint` | Get total staked tokens |
| `get-oracle` | - | `principal` | Get oracle address |
| `is-voting-open` | `paper-id: uint` | `bool` | Check if voting is active |
| `get-balance` | `account: principal` | `uint` | Get token balance |
| `get-approval-percentage` | `paper-id: uint` | `uint` | Get current approval percentage |
| `meets-acceptance-criteria` | `paper-id: uint` | `bool` | Check if paper meets criteria |

## Deployment Guide

### Local Development (Devnet)

1. Start the local Devnet:

```bash
cd PeerReview_contract
clarinet devnet start
```

2. Deploy the contract:

```bash
clarinet deployments apply -p deployments/default.devnet-plan.yaml
```

### Testnet Deployment

1. Configure your testnet wallet in `settings/Testnet.toml`

2. Generate deployment plan:

```bash
clarinet deployments generate --testnet
```

3. Deploy to testnet:

```bash
clarinet deployments apply -p deployments/default.testnet-plan.yaml
```

### Mainnet Deployment

1. Configure mainnet settings in `settings/Mainnet.toml`

2. Generate mainnet deployment plan:

```bash
clarinet deployments generate --mainnet
```

3. Review the deployment plan carefully before proceeding

4. Deploy to mainnet:

```bash
clarinet deployments apply -p deployments/default.mainnet-plan.yaml
```

### Post-Deployment Setup

After deployment, the contract owner should:

1. Mint initial tokens for distribution:

```clarity
(contract-call? .PeerReview mint-tokens 'SP... u1000000)
```

2. Set the oracle address if using external verification:

```clarity
(contract-call? .PeerReview set-oracle 'SP...)
```

## Security Notes

### Access Control

- **Contract Owner**: Has exclusive rights to mint tokens and set the oracle address
- **Oracle**: Can only verify papers that have already been accepted through voting
- **Reviewers**: Must maintain minimum stake to participate; cannot review their own papers

### Economic Security

- **Stake Requirements**: The 1,000 token minimum stake creates an economic barrier against Sybil attacks
- **Stake-Weighted Voting**: Larger stakes have proportionally more voting power, aligning economic incentives with platform integrity
- **Stake Lock**: Reviewers cannot withdraw below minimum stake while active

### Operational Security

- **Time-Bounded Operations**: Voting periods are enforced by block height, preventing late votes
- **Status Validation**: All operations validate paper status before execution
- **Self-Review Prevention**: Authors are explicitly prevented from reviewing their own submissions

### Recommendations

1. **Token Distribution**: Carefully manage initial token distribution to prevent concentration of voting power
2. **Oracle Selection**: Choose a trusted and reliable oracle for paper verification
3. **Monitoring**: Implement off-chain monitoring for voting patterns and potential collusion
4. **Upgrades**: Consider implementing a proxy pattern if future upgrades may be needed
5. **Key Management**: Secure the contract owner private key as it controls token minting

### Known Limitations

- Papers cannot be updated after submission; authors must submit a new paper
- Voting periods are fixed and cannot be extended
- No mechanism for reviewer slashing in case of malicious behavior (future consideration)
- Oracle verification is binary with no appeals process

## License

This project is licensed under the MIT License - see the LICENSE file for details.

---

For questions, issues, or contributions, please open an issue on the GitHub repository.
