# Decentralized Mutual Aid Insurance Protocol

## Overview

A trustless community insurance system built on the Stacks blockchain where members pool STX tokens to create a shared insurance fund. Members earn yield on staked tokens and can submit claims for community review through administrative approval.

## Core Features

### Member Staking
- Stake STX tokens to join the insurance pool
- Earn yield rewards on staked amounts
- Withdraw stakes after a lock period
- Minimum stake requirement: 1 STX

### Claims System
- File insurance claims with detailed descriptions
- Maximum claim payout: 100 STX
- Administrative review and approval process
- Track claim status (pending, approved, denied)

### Yield Generation
- Configurable yield rate (default 1%, max 10%)
- Automatic yield calculation based on stake duration
- Claim accumulated rewards at any time

### Governance
- Administrative controls for protocol parameters
- Adjustable yield rates and approval thresholds
- Emergency fund recovery mechanism

## Technical Specifications

### Constants

| Parameter | Value | Description |
|-----------|-------|-------------|
| Minimum Stake | 1,000,000 microSTX (1 STX) | Minimum amount to join pool |
| Maximum Claim | 100,000,000 microSTX (100 STX) | Maximum payout per claim |
| Lock Period | 144 blocks (~24 hours) | Time before unstaking allowed |
| Max Yield Rate | 1000 basis points (10%) | Maximum annual yield rate |
| Min Description Length | 5 characters | Minimum claim description length |

### Data Structures

#### Member Stakes Map
Tracks individual member staking information:
- Staked amount
- Stake block height
- Last yield claim block

#### Claim Requests Map
Stores all insurance claims:
- Claimant address
- Claim amount
- Description
- Submission block
- Status (pending/approved/denied)

### State Variables

- **pool-total-balance**: Total STX held in the insurance pool
- **total-payouts**: Cumulative amount paid for approved claims
- **claim-id-counter**: Unique identifier for claims
- **yield-rate-bps**: Current yield rate in basis points (default 100 = 1%)
- **approval-threshold-bps**: Claim approval threshold (default 5100 = 51%)

## Public Functions

### For Members

#### stake-tokens
```clarity
(stake-tokens (amount-to-stake uint))
```
Stake STX tokens into the insurance pool. New members are registered, existing members add to their stake.

#### unstake-tokens
```clarity
(unstake-tokens (amount-to-withdraw uint))
```
Withdraw staked tokens after the lock period expires. Automatically claims pending yield.

#### collect-yield-rewards
```clarity
(collect-yield-rewards)
```
Claim accumulated yield rewards based on stake amount and duration.

#### file-claim
```clarity
(file-claim (requested-amount uint) (claim-description (string-utf8 256)))
```
Submit an insurance claim for review. Requires active membership and valid claim amount.

### For Administrators

#### process-claim
```clarity
(process-claim (claim-id uint) (should-approve bool))
```
Approve or deny insurance claims. Transfers funds for approved claims.

#### set-yield-rate
```clarity
(set-yield-rate (new-rate-bps uint))
```
Adjust the yield rate offered to stakers (max 10%).

#### set-approval-threshold
```clarity
(set-approval-threshold (new-threshold-bps uint))
```
Modify the approval threshold for claims (0-100%).

#### withdraw-pool-funds
```clarity
(withdraw-pool-funds (withdrawal-amount uint) (recipient-address principal))
```
Emergency function to recover funds from the pool (admin only).

## Read-Only Functions

- **get-member-stake-info**: Retrieve complete staking information for a member
- **get-claim-details**: Get details for a specific claim by ID
- **get-current-pool-balance**: View total pool balance
- **get-cumulative-payouts**: View total payouts distributed
- **get-current-yield-rate**: Check current yield rate
- **get-approval-threshold**: Check approval threshold
- **calculate-pending-yield**: Calculate unclaimed yield for a member
- **is-stake-unlocked**: Check if stake lock period has elapsed
- **is-valid-recipient**: Validate recipient address for transfers

## Error Codes

| Code | Description |
|------|-------------|
| u100 | Unauthorized access |
| u101 | Insufficient funds |
| u102 | Member does not exist |
| u103 | Claim already resolved |
| u104 | Claim denied |
| u105 | Stake amount too small |
| u106 | Funds still locked |
| u107 | Threshold out of bounds |
| u108 | Invalid claim amount |
| u109 | Yield rate excessive |
| u110 | Invalid parameter |
| u111 | Description too short |
| u112 | Invalid recipient |
| u113 | Claim not found |

## Usage Examples

### Joining the Pool
```clarity
;; Stake 10 STX to join the insurance pool
(contract-call? .insurance-protocol stake-tokens u10000000)
```

### Filing a Claim
```clarity
;; File a claim for 5 STX with description
(contract-call? .insurance-protocol file-claim u5000000 u"Medical emergency treatment costs")
```

### Claiming Yield
```clarity
;; Collect accumulated yield rewards
(contract-call? .insurance-protocol collect-yield-rewards)
```

### Unstaking
```clarity
;; Withdraw 5 STX after lock period
(contract-call? .insurance-protocol unstake-tokens u5000000)
```

## Security Considerations

1. **Lock Period**: Prevents immediate withdrawal to ensure pool stability
2. **Claim Limits**: Maximum payout caps protect pool solvency
3. **Administrative Controls**: Centralized review prevents fraudulent claims
4. **Yield Caps**: Maximum yield rate prevents unsustainable payouts
5. **Validation**: Recipient and parameter validation prevents exploitation

## Deployment Requirements

- Stacks blockchain compatible environment
- Clarity smart contract support
- Administrative address configured as contract deployer