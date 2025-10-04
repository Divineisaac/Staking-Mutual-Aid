;; Decentralized Mutual Aid Insurance Protocol Contract
;; 
;; A trustless community insurance system where members pool STX tokens to create
;; a shared insurance fund. Members earn yield on staked tokens and can submit claims
;; for community review. Claims are resolved through administrative approval with
;; built-in safeguards for fair distribution and fund sustainability.

;; Contract administrator with governance privileges
(define-constant contract-admin tx-sender)

;; Minimum stake amount required to join the pool (1 STX)
(define-constant min-stake-amount u1000000)

;; Maximum payout allowed per claim (100 STX)
(define-constant max-claim-payout u100000000)

;; Lock period for staked funds measured in blocks (~24 hours)
(define-constant lock-period-blocks u144)

;; Maximum annual yield rate in basis points (10%)
(define-constant max-yield-rate-bps u1000)

;; Minimum character length for claim descriptions
(define-constant min-claim-description-length u5)

;; Authorization and access control errors
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-INSUFFICIENT-FUNDS (err u101))
(define-constant ERR-MEMBER-NOT-EXISTS (err u102))

;; Claim processing errors
(define-constant ERR-CLAIM-ALREADY-RESOLVED (err u103))
(define-constant ERR-CLAIM-DENIED (err u104))
(define-constant ERR-CLAIM-NOT-FOUND (err u113))

;; Validation errors
(define-constant ERR-STAKE-TOO-SMALL (err u105))
(define-constant ERR-FUNDS-STILL-LOCKED (err u106))
(define-constant ERR-THRESHOLD-OUT-OF-BOUNDS (err u107))
(define-constant ERR-INVALID-CLAIM-AMOUNT (err u108))
(define-constant ERR-YIELD-RATE-EXCESSIVE (err u109))
(define-constant ERR-PARAMETER-INVALID (err u110))
(define-constant ERR-DESCRIPTION-TOO-SHORT (err u111))
(define-constant ERR-RECIPIENT-INVALID (err u112))

;; Tracks individual member stakes and yield information
(define-map member-stakes
  { member-address: principal }
  { 
    staked-amount: uint,
    stake-block-height: uint,
    last-yield-claim-block: uint
  }
)

;; Stores all insurance claim requests and their resolution status
(define-map claim-requests
  { claim-id: uint }
  { 
    claimant-address: principal,
    claim-amount: uint,
    description: (string-utf8 256),
    submitted-at-block: uint,
    status: (string-utf8 10)
  }
)

;; Total STX held in the community insurance pool
(define-data-var pool-total-balance uint u0)

;; Cumulative amount paid out for approved claims
(define-data-var total-payouts uint u0)

;; Counter for generating unique claim identifiers
(define-data-var claim-id-counter uint u0)

;; Current yield rate offered to stakers in basis points (default 1%)
(define-data-var yield-rate-bps uint u100)

;; Percentage threshold for claim approval in basis points (default 51%)
(define-data-var approval-threshold-bps uint u5100)

;; Retrieves complete staking information for a member
(define-read-only (get-member-stake-info (member-address principal))
  (default-to
    { staked-amount: u0, stake-block-height: u0, last-yield-claim-block: u0 }
    (map-get? member-stakes { member-address: member-address })
  )
)

;; Retrieves details for a specific claim by ID
(define-read-only (get-claim-details (claim-id uint))
  (map-get? claim-requests { claim-id: claim-id })
)

;; Returns current total balance in the insurance pool
(define-read-only (get-current-pool-balance)
  (var-get pool-total-balance)
)

;; Returns cumulative amount distributed to approved claims
(define-read-only (get-cumulative-payouts)
  (var-get total-payouts)
)

;; Returns current yield rate in basis points
(define-read-only (get-current-yield-rate)
  (var-get yield-rate-bps)
)

;; Returns current approval threshold in basis points
(define-read-only (get-approval-threshold)
  (var-get approval-threshold-bps)
)

;; Validates minimum length requirement for text input
(define-read-only (check-text-length (text-input (string-utf8 256)))
  (len text-input)
)

;; Verifies that recipient address is valid and not a system address
(define-read-only (is-valid-recipient (recipient-address principal))
  (and 
    (not (is-eq recipient-address (as-contract tx-sender)))
    (not (is-eq recipient-address 'SP000000000000000000002Q6VF78))
  )
)

;; Calculates pending yield rewards for a member based on stake and time
(define-read-only (calculate-pending-yield (member-address principal))
  (let (
    (stake-info (get-member-stake-info member-address))
    (stake-amount (get staked-amount stake-info))
    (last-claim-block (get last-yield-claim-block stake-info))
    (blocks-elapsed (- block-height last-claim-block))
  )
    (if (> stake-amount u0)
      (/ (* (* stake-amount blocks-elapsed) (var-get yield-rate-bps)) u10000)
      u0
    )
  )
)

;; Checks if the lock period has elapsed for a member's stake
(define-read-only (is-stake-unlocked (member-address principal))
  (let (
    (stake-info (get-member-stake-info member-address))
    (stake-height (get stake-block-height stake-info))
    (blocks-passed (- block-height stake-height))
  )
    (>= blocks-passed lock-period-blocks)
  )
)

;; Allows members to stake STX tokens into the insurance pool
(define-public (stake-tokens (amount-to-stake uint))
  (let (
    (current-stake-info (get-member-stake-info tx-sender))
    (existing-stake (get staked-amount current-stake-info))
  )
    ;; Validate minimum stake requirement
    (asserts! (>= amount-to-stake min-stake-amount) ERR-STAKE-TOO-SMALL)
    
    ;; Transfer tokens from member to contract
    (try! (stx-transfer? amount-to-stake tx-sender (as-contract tx-sender)))
    
    ;; Update member record based on existing membership status
    (if (> existing-stake u0)
      (begin
        ;; Existing member: collect pending yield first
        (try! (collect-yield-rewards))
        (map-set member-stakes
          { member-address: tx-sender }
          { 
            staked-amount: (+ existing-stake amount-to-stake),
            stake-block-height: block-height,
            last-yield-claim-block: block-height
          }
        )
      )
      (begin
        ;; New member: create initial stake record
        (map-set member-stakes
          { member-address: tx-sender }
          { 
            staked-amount: amount-to-stake,
            stake-block-height: block-height,
            last-yield-claim-block: block-height
          }
        )
      )
    )
    
    ;; Increment total pool balance
    (var-set pool-total-balance (+ (var-get pool-total-balance) amount-to-stake))
    
    (ok amount-to-stake)
  )
)

;; Allows members to withdraw their staked tokens after lock period
(define-public (unstake-tokens (amount-to-withdraw uint))
  (let (
    (stake-info (get-member-stake-info tx-sender))
    (current-stake (get staked-amount stake-info))
    (stake-height (get stake-block-height stake-info))
  )
    ;; Verify member has sufficient staked balance
    (asserts! (>= current-stake amount-to-withdraw) ERR-INSUFFICIENT-FUNDS)
    
    ;; Verify lock period has expired
    (asserts! (>= (- block-height stake-height) lock-period-blocks) ERR-FUNDS-STILL-LOCKED)
    
    ;; Claim any pending yield before withdrawing
    (try! (collect-yield-rewards))
    
    ;; Transfer tokens back to member
    (try! (as-contract (stx-transfer? amount-to-withdraw (as-contract tx-sender) tx-sender)))
    
    ;; Update member stake record
    (map-set member-stakes
      { member-address: tx-sender }
      { 
        staked-amount: (- current-stake amount-to-withdraw),
        stake-block-height: stake-height,
        last-yield-claim-block: block-height
      }
    )
    
    ;; Decrease total pool balance
    (var-set pool-total-balance (- (var-get pool-total-balance) amount-to-withdraw))
    
    (ok amount-to-withdraw)
  )
)

;; Allows members to claim accumulated yield rewards
(define-public (collect-yield-rewards)
  (let (
    (stake-info (get-member-stake-info tx-sender))
    (current-stake (get staked-amount stake-info))
    (pending-yield (calculate-pending-yield tx-sender))
  )
    ;; Verify member has an active stake
    (asserts! (> current-stake u0) ERR-MEMBER-NOT-EXISTS)
    
    ;; Process yield distribution if any is available
    (if (> pending-yield u0)
      (begin
        ;; Transfer yield rewards to member
        (try! (as-contract (stx-transfer? pending-yield (as-contract tx-sender) tx-sender)))
        
        ;; Update last yield claim timestamp
        (map-set member-stakes
          { member-address: tx-sender }
          { 
            staked-amount: current-stake,
            stake-block-height: (get stake-block-height stake-info),
            last-yield-claim-block: block-height
          }
        )
        
        (ok pending-yield)
      )
      (ok u0)
    )
  )
)

;; Allows members to submit insurance claims for review
(define-public (file-claim (requested-amount uint) (claim-description (string-utf8 256)))
  (let (
    (stake-info (get-member-stake-info tx-sender))
    (member-stake (get staked-amount stake-info))
    (new-claim-id (var-get claim-id-counter))
    (description-length (check-text-length claim-description))
  )
    ;; Verify member eligibility through active stake
    (asserts! (> member-stake u0) ERR-MEMBER-NOT-EXISTS)
    
    ;; Validate claim amount is within allowed range
    (asserts! (and (> requested-amount u0) (<= requested-amount max-claim-payout)) 
              ERR-INVALID-CLAIM-AMOUNT)
    
    ;; Validate claim description meets minimum length
    (asserts! (>= description-length min-claim-description-length) 
              ERR-DESCRIPTION-TOO-SHORT)
    
    ;; Create new claim record
    (map-set claim-requests
      { claim-id: new-claim-id }
      { 
        claimant-address: tx-sender,
        claim-amount: requested-amount,
        description: claim-description,
        submitted-at-block: block-height,
        status: u"pending"
      }
    )
    
    ;; Increment claim ID counter for next submission
    (var-set claim-id-counter (+ new-claim-id u1))
    
    (ok new-claim-id)
  )
)

;; Administrative function to approve or deny insurance claims
(define-public (process-claim (claim-id uint) (should-approve bool))
  (let (
    ;; Retrieve and validate claim exists
    (claim-info (unwrap! (get-claim-details claim-id) ERR-CLAIM-NOT-FOUND))
    (claimant (get claimant-address claim-info))
    (payout-amount (get claim-amount claim-info))
    (current-status (get status claim-info))
    (claim-description (get description claim-info))
    (submission-block (get submitted-at-block claim-info))
    ;; Create validated claim reference
    (claim-key { claim-id: claim-id })
  )
    ;; Verify caller has administrative privileges
    (asserts! (is-eq tx-sender contract-admin) ERR-UNAUTHORIZED-ACCESS)
    
    ;; Verify claim hasn't been resolved already
    (asserts! (is-eq current-status u"pending") ERR-CLAIM-ALREADY-RESOLVED)
    
    ;; Verify sufficient pool funds for approved claims
    (asserts! (or (not should-approve) (>= (var-get pool-total-balance) payout-amount)) 
              ERR-INSUFFICIENT-FUNDS)
    
    (if should-approve
      (begin
        ;; Process approved claim payout
        (try! (as-contract (stx-transfer? payout-amount (as-contract tx-sender) claimant)))
        
        ;; Update claim status to approved
        (map-set claim-requests
          claim-key
          { 
            claimant-address: claimant,
            claim-amount: payout-amount,
            description: claim-description,
            submitted-at-block: submission-block,
            status: u"approved"
          }
        )
        
        ;; Update protocol financial tracking
        (var-set total-payouts (+ (var-get total-payouts) payout-amount))
        (var-set pool-total-balance (- (var-get pool-total-balance) payout-amount))
        
        (ok true)
      )
      (begin
        ;; Update claim status to denied
        (map-set claim-requests
          claim-key
          { 
            claimant-address: claimant,
            claim-amount: payout-amount,
            description: claim-description,
            submitted-at-block: submission-block,
            status: u"denied"
          }
        )
        
        (ok false)
      )
    )
  )
)

;; Administrative function to adjust yield rate for stakers
(define-public (set-yield-rate (new-rate-bps uint))
  (begin
    ;; Verify administrative authorization
    (asserts! (is-eq tx-sender contract-admin) ERR-UNAUTHORIZED-ACCESS)
    
    ;; Validate yield rate doesn't exceed maximum
    (asserts! (<= new-rate-bps max-yield-rate-bps) ERR-YIELD-RATE-EXCESSIVE)
    
    ;; Update yield rate
    (var-set yield-rate-bps new-rate-bps)
    
    (ok new-rate-bps)
  )
)

;; Administrative function to modify claim approval threshold
(define-public (set-approval-threshold (new-threshold-bps uint))
  (begin
    ;; Verify administrative privileges
    (asserts! (is-eq tx-sender contract-admin) ERR-UNAUTHORIZED-ACCESS)
    
    ;; Validate threshold is within valid percentage range
    (asserts! (<= new-threshold-bps u10000) ERR-THRESHOLD-OUT-OF-BOUNDS)
    (asserts! (> new-threshold-bps u0) ERR-PARAMETER-INVALID)
    
    ;; Update approval threshold
    (var-set approval-threshold-bps new-threshold-bps)
    
    (ok new-threshold-bps)
  )
)

;; Emergency administrative function to recover funds from pool
(define-public (withdraw-pool-funds (withdrawal-amount uint) (recipient-address principal))
  (begin
    ;; Verify administrative authority
    (asserts! (is-eq tx-sender contract-admin) ERR-UNAUTHORIZED-ACCESS)
    
    ;; Validate recipient address is legitimate
    (asserts! (is-valid-recipient recipient-address) ERR-RECIPIENT-INVALID)
    
    ;; Verify withdrawal amount doesn't exceed pool balance
    (asserts! (<= withdrawal-amount (var-get pool-total-balance)) ERR-INSUFFICIENT-FUNDS)
    
    ;; Execute fund transfer
    (try! (as-contract (stx-transfer? withdrawal-amount (as-contract tx-sender) recipient-address)))
    
    ;; Update pool balance
    (var-set pool-total-balance (- (var-get pool-total-balance) withdrawal-amount))
    
    (ok withdrawal-amount)
  )
)