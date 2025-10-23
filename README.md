# PeerChain

A decentralized peer review protocol with cryptographic validation built on the Stacks blockchain using Clarity smart contracts.

## Overview

PeerChain is a transparent, trustless peer review system that enables submission of research papers, assignment of authorized reviewers, and cryptographic validation of reviews with built-in reputation tracking. The protocol ensures integrity through blockchain immutability and cryptographic signatures while maintaining reviewer accountability.

## Features

- **Paper Submission Management**: Authors can submit research papers with cryptographic content hashing (SHA256)
- **Authorized Reviewer System**: Only verified reviewers can submit reviews, ensuring quality control
- **Cryptographic Validation**: Reviews include cryptographic signatures (secp256k1) for authenticity verification
- **Reputation Tracking**: Automatic calculation and tracking of reviewer reputation based on review history
- **Automated Status Management**: Submissions automatically transition through review stages
- **Consensus-Based Approval**: Papers are accepted/rejected based on configurable reviewer consensus thresholds
- **Duplicate Prevention**: Ensures reviewers cannot review the same submission multiple times
- **Transparent Review Process**: All submissions and reviews are permanently recorded on-chain

## Technical Specifications

### Blockchain Platform
- **Blockchain**: Stacks
- **Language**: Clarity v3
- **Epoch**: Latest

### Contract Details
- **Contract Name**: PeerChain
- **Version**: 1.0.0
- **Default Minimum Reviewers**: 3

### Review Status Workflow
1. **PENDING** (u1) - Submission awaiting reviews
2. **UNDER-REVIEW** (u2) - At least one review submitted
3. **REVIEWED** (u3) - All reviews completed
4. **ACCEPTED** (u4) - Approved by majority (≥50% approval)
5. **REJECTED** (u5) - Rejected by majority (<50% approval)

### Data Structures

#### Submissions
- `submission-id`: Unique identifier
- `author`: Principal address of the paper author
- `title`: Paper title (max 256 ASCII characters)
- `content-hash`: SHA256 hash of paper content (32 bytes)
- `timestamp`: Block height at submission
- `status`: Current review status
- `reviewer-count`: Number of submitted reviews
- `approval-count`: Number of approving reviews

#### Reviews
- `review-id`: Unique identifier
- `submission-id`: Associated paper submission
- `reviewer`: Principal address of the reviewer
- `review-hash`: SHA256 hash of review content (32 bytes)
- `signature`: Cryptographic signature (65 bytes)
- `score`: Review score (0-100)
- `approved`: Boolean approval status
- `timestamp`: Block height at review submission

#### Reviewer Reputation
- `total-reviews`: Total number of reviews submitted
- `avg-score`: Average score across all reviews
- `verified`: Verification status

## Installation

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity development environment
- [Stacks CLI](https://docs.stacks.co/docs/understand-stacks/command-line-interface)

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd PeerChain
```

2. Install Clarinet (if not already installed):
```bash
# macOS
brew install clarinet

# Other platforms - see https://github.com/hirosystems/clarinet
```

3. Verify installation:
```bash
clarinet --version
```

4. Check the contract:
```bash
cd PeerChain_contract
clarinet check
```

5. Run tests (if available):
```bash
clarinet test
```

## Usage Examples

### Initialize Development Console

```bash
cd PeerChain_contract
clarinet console
```

### Submit a Paper

```clarity
(contract-call? .PeerChain submit-paper
    "Quantum Computing Applications in Cryptography"
    0x1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef)
```

### Authorize a Reviewer (Contract Owner Only)

```clarity
(contract-call? .PeerChain authorize-reviewer
    'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
    "Quantum Computing")
```

### Submit a Review (Authorized Reviewer Only)

```clarity
(contract-call? .PeerChain submit-review
    u1  ;; submission-id
    0xabcdef1234567890abcdef1234567890abcdef1234567890abcdef1234567890  ;; review-hash
    0x1234...  ;; 65-byte signature
    u85  ;; score (0-100)
    true)  ;; approved
```

### Query Submission Details

```clarity
(contract-call? .PeerChain get-submission u1)
```

### Check Reviewer Status

```clarity
(contract-call? .PeerChain is-authorized-reviewer
    'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

### Get Reviewer Reputation

```clarity
(contract-call? .PeerChain get-reviewer-reputation
    'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

### Verify Review Signature

```clarity
(contract-call? .PeerChain verify-review-signature
    u1  ;; review-id
    0x02...)  ;; 33-byte public key
```

## Contract Functions Documentation

### Public Functions

#### `submit-paper`
Submits a new research paper for peer review.

**Parameters:**
- `title` (string-ascii 256): Paper title
- `content-hash` (buff 32): SHA256 hash of paper content

**Returns:** `(response uint uint)` - Submission ID on success

**Errors:**
- `ERR-INVALID-PARAMS` (u106): Invalid title or hash format

---

#### `authorize-reviewer`
Authorizes a reviewer to submit reviews (owner only).

**Parameters:**
- `reviewer` (principal): Reviewer's principal address
- `specialization` (string-ascii 64): Reviewer's area of expertise

**Returns:** `(response bool uint)`

**Errors:**
- `ERR-OWNER-ONLY` (u100): Caller is not contract owner
- `ERR-INVALID-PARAMS` (u106): Invalid specialization

---

#### `submit-review`
Submits a cryptographically signed review for a paper.

**Parameters:**
- `submission-id` (uint): Target submission ID
- `review-hash` (buff 32): SHA256 hash of review content
- `signature` (buff 65): Cryptographic signature
- `score` (uint): Review score (0-100)
- `approved` (bool): Approval decision

**Returns:** `(response uint uint)` - Review ID on success

**Errors:**
- `ERR-NOT-FOUND` (u101): Submission not found
- `ERR-UNAUTHORIZED` (u102): Reviewer not authorized or is the author
- `ERR-ALREADY-REVIEWED` (u105): Reviewer already reviewed this submission
- `ERR-INVALID-PARAMS` (u106): Invalid hash, signature, or score
- `ERR-INVALID-STATUS` (u104): Submission not in reviewable status

---

#### `finalize-submission`
Finalizes submission status based on review consensus.

**Parameters:**
- `submission-id` (uint): Submission to finalize

**Returns:** `(response uint uint)` - Final status code

**Errors:**
- `ERR-NOT-FOUND` (u101): Submission not found
- `ERR-INVALID-STATUS` (u104): Insufficient reviews or already finalized

**Logic:**
- Requires minimum number of reviews (default: 3)
- Accepts if approval rate ≥ 50%
- Rejects if approval rate < 50%

---

#### `set-min-reviewers`
Updates the minimum required reviewers (owner only).

**Parameters:**
- `new-min` (uint): New minimum reviewer count

**Returns:** `(response bool uint)`

**Errors:**
- `ERR-OWNER-ONLY` (u100): Caller is not contract owner
- `ERR-INVALID-PARAMS` (u106): Invalid minimum value

---

### Read-Only Functions

#### `get-submission`
Retrieves submission details.

**Parameters:** `submission-id` (uint)
**Returns:** Submission data or error

---

#### `get-review`
Retrieves review details.

**Parameters:** `review-id` (uint)
**Returns:** Review data or error

---

#### `has-reviewed`
Checks if a reviewer has reviewed a specific submission.

**Parameters:** `submission-id` (uint), `reviewer` (principal)
**Returns:** `(response bool uint)`

---

#### `get-reviewer-reputation`
Retrieves reviewer reputation data.

**Parameters:** `reviewer` (principal)
**Returns:** Reputation data including total reviews, average score, and verification status

---

#### `is-authorized-reviewer`
Checks if a principal is an authorized reviewer.

**Parameters:** `reviewer` (principal)
**Returns:** `(response bool uint)`

---

#### `get-submission-count`
Returns total number of submissions.

**Returns:** `(response uint uint)`

---

#### `get-review-count`
Returns total number of reviews.

**Returns:** `(response uint uint)`

---

#### `get-min-reviewers`
Returns current minimum reviewer requirement.

**Returns:** `(response uint uint)`

---

#### `verify-review-signature`
Verifies the cryptographic signature of a review using secp256k1.

**Parameters:** `review-id` (uint), `public-key` (buff 33)
**Returns:** `(response bool uint)` - True if signature is valid

---

## Deployment Guide

### Local Development (Devnet)

1. Start Clarinet console:
```bash
clarinet console
```

2. Deploy and interact with the contract in the REPL.

### Testnet Deployment

1. Configure your deployment in `settings/Testnet.toml`

2. Deploy using Clarinet:
```bash
clarinet deployments apply -p testnet
```

3. Verify deployment on [Stacks Explorer (Testnet)](https://explorer.stacks.co/?chain=testnet)

### Mainnet Deployment

1. Configure your deployment in `settings/Mainnet.toml`

2. Review and test thoroughly on testnet before mainnet deployment

3. Deploy to mainnet:
```bash
clarinet deployments apply -p mainnet
```

4. Verify deployment on [Stacks Explorer](https://explorer.stacks.co/)

**Important:** Ensure you have sufficient STX tokens for deployment costs.

## Security Notes

### Implemented Security Features

1. **Access Control**:
   - Only contract owner can authorize reviewers
   - Only authorized reviewers can submit reviews
   - Authors cannot review their own submissions

2. **Data Integrity**:
   - Content hashing (SHA256) ensures paper integrity
   - Cryptographic signatures (secp256k1) prevent review tampering
   - Immutable blockchain storage

3. **Duplicate Prevention**:
   - Reviewers cannot review the same submission twice
   - Enforced through `reviewer-submissions` mapping

4. **Input Validation**:
   - Title length validation (non-empty, max 256 chars)
   - Hash length validation (exactly 32 bytes)
   - Signature length validation (exactly 65 bytes)
   - Score range validation (0-100)

5. **Status Management**:
   - Submissions can only be reviewed in appropriate states
   - Prevents manipulation of finalized submissions

### Security Considerations

1. **Private Data**:
   - Paper content and review details are stored as hashes, not full text
   - Actual content should be stored off-chain with on-chain verification

2. **Signature Verification**:
   - The contract provides signature verification functionality
   - Callers should verify signatures match the expected reviewer's public key

3. **Reputation System**:
   - Reputation scores are calculated automatically
   - Consider implementing additional checks for gaming prevention

4. **Minimum Reviewers**:
   - Default minimum is 3 reviewers
   - Owner can adjust based on field requirements
   - Higher minimums increase consensus reliability

5. **Finalization**:
   - Automatic finalization occurs when minimum reviews reached
   - Manual finalization available if needed
   - 50% threshold for acceptance (configurable by modifying contract)

### Recommended Practices

- Always verify review signatures using `verify-review-signature`
- Store paper content and review details in decentralized storage (IPFS, Gaia)
- Only share content hashes on-chain
- Implement additional off-chain verification for critical submissions
- Regularly audit reviewer authorization list
- Monitor reputation scores for unusual patterns
- Consider implementing time-based review deadlines (future enhancement)

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-OWNER-ONLY | Action restricted to contract owner |
| u101 | ERR-NOT-FOUND | Requested entity does not exist |
| u102 | ERR-UNAUTHORIZED | Caller lacks required authorization |
| u103 | ERR-ALREADY-EXISTS | Entity already exists |
| u104 | ERR-INVALID-STATUS | Operation invalid for current status |
| u105 | ERR-ALREADY-REVIEWED | Reviewer already submitted review |
| u106 | ERR-INVALID-PARAMS | Invalid function parameters |

## Contributing

Contributions are welcome! Please follow these guidelines:

1. Fork the repository
2. Create a feature branch
3. Write comprehensive tests for new functionality
4. Ensure all tests pass with `clarinet test`
5. Follow Clarity best practices and style guidelines
6. Submit a pull request with detailed description

## License

This project is open source. Please add your specific license information.

## Support

For issues, questions, or contributions, please open an issue in the project repository.

## Roadmap

Potential future enhancements:
- Time-based review deadlines
- Multi-tier reviewer authorization levels
- Reviewer dispute resolution mechanism
- Incentive/reward system for quality reviews
- Integration with decentralized storage solutions
- Advanced reputation algorithms
- Review appeal process
- Specialized review categories

---

**Version**: 1.0.0
**Last Updated**: 2024
