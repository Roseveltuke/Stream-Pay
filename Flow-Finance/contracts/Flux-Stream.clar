;; StreamPay: Continuous Payment Protocol Smart Contract
;; A decentralized streaming payment system enabling real-time financial flows
;; Perfect for salaries, subscriptions, vesting schedules, and any time-based payments
;; Built on Stacks blockchain with support for STX and SIP-010 fungible tokens

;; Import SIP-010 fungible token trait for custom token support
(use-trait fungible-token-trait .sip-010-trait.sip-010-trait)

;; Error constants
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-STREAM-NOT-FOUND (err u101))
(define-constant ERR-STREAM-ALREADY-CANCELLED (err u102))
(define-constant ERR-INSUFFICIENT-BALANCE (err u103))
(define-constant ERR-INVALID-TIME-RANGE (err u104))
(define-constant ERR-INVALID-AMOUNT (err u105))
(define-constant ERR-STREAM-COMPLETED (err u106))
(define-constant ERR-NO-WITHDRAWABLE-FUNDS (err u107))
(define-constant ERR-SAME-SENDER-RECIPIENT (err u108))
(define-constant ERR-ZERO-TRANSFER-AMOUNT (err u109))
(define-constant ERR-INVALID-STREAM-IDENTIFIER (err u110))

;; Core data structure for payment streams
(define-map continuous-payment-streams
  { stream-identifier: uint }
  {
    stream-creator: principal,
    funds-recipient: principal,
    token-contract: (optional principal),
    payment-start-block: uint,
    payment-end-block: uint,
    total-stream-amount: uint,
    amount-already-withdrawn: uint,
    is-stream-cancelled: bool
  }
)

;; Global counter for generating unique stream identifiers
(define-data-var next-stream-identifier uint u1)

;; Utility function to find the smaller of two numbers
(define-private (get-smaller-value (first-number uint) (second-number uint))
  (if (<= first-number second-number) 
    first-number 
    second-number)
)

;; Validates that a stream identifier exists in the system
(define-private (is-stream-identifier-valid (stream-identifier uint))
  (and 
    (> stream-identifier u0) 
    (< stream-identifier (var-get next-stream-identifier)))
)

;; Calculates how much money can currently be withdrawn from a stream
;; Uses block-based proportional calculation for active streams
(define-private (calculate-withdrawable-amount (stream-identifier uint))
  (let (
    (stream-info (unwrap! (map-get? continuous-payment-streams { stream-identifier: stream-identifier }) ERR-STREAM-NOT-FOUND))
    (current-block-height block-height)
    (stream-start (get payment-start-block stream-info))
    (stream-end (get payment-end-block stream-info))
    (total-amount (get total-stream-amount stream-info))
    (withdrawn-so-far (get amount-already-withdrawn stream-info))
    (stream-cancelled (get is-stream-cancelled stream-info))
  )
    (if stream-cancelled
      ERR-STREAM-ALREADY-CANCELLED
      (if (> current-block-height stream-end)
        ;; Stream has finished - all remaining funds are withdrawable
        (ok (- total-amount withdrawn-so-far))
        ;; Stream is active - calculate proportional amount based on elapsed blocks
        (let (
          (total-stream-duration (- stream-end stream-start))
          (blocks-elapsed (- (get-smaller-value current-block-height stream-end) stream-start))
          ;; Calculate how much has been earned proportionally
          (amount-earned-so-far (/ (* total-amount blocks-elapsed) total-stream-duration))
        )
          (ok (- amount-earned-so-far withdrawn-so-far))
        )
      )
    )
  )
)

;; Safely transfers STX tokens, handling zero amounts gracefully
(define-private (transfer-stx-safely (transfer-amount uint) (recipient-address principal))
  (if (> transfer-amount u0)
    (as-contract (stx-transfer? transfer-amount (as-contract tx-sender) recipient-address))
    (ok true)
  )
)

;; Creates a new STX-based payment stream
;; Transfers STX from sender to contract and sets up streaming parameters
(define-public (create-stx-payment-stream 
  (recipient-address principal) 
  (start-block uint) 
  (end-block uint) 
  (total-payment uint))
  (begin
    ;; Input validation
    (asserts! (not (is-eq tx-sender recipient-address)) ERR-SAME-SENDER-RECIPIENT)
    (asserts! (> end-block start-block) ERR-INVALID-TIME-RANGE)
    (asserts! (>= start-block block-height) ERR-INVALID-TIME-RANGE)
    (asserts! (> total-payment u0) ERR-INVALID-AMOUNT)
    
    ;; Lock STX tokens in the contract
    (asserts! (is-ok (stx-transfer? total-payment tx-sender (as-contract tx-sender))) 
              ERR-INSUFFICIENT-BALANCE)
    
    ;; Create the new stream record
    (let ((current-stream-id (var-get next-stream-identifier)))
      (map-set continuous-payment-streams 
        { stream-identifier: current-stream-id }
        {
          stream-creator: tx-sender,
          funds-recipient: recipient-address,
          token-contract: none,
          payment-start-block: start-block,
          payment-end-block: end-block,
          total-stream-amount: total-payment,
          amount-already-withdrawn: u0,
          is-stream-cancelled: false
        }
      )
      
      ;; Increment the stream identifier counter
      (var-set next-stream-identifier (+ current-stream-id u1))
      
      (ok current-stream-id)
    )
  )
)

;; Creates a new token-based payment stream using SIP-010 tokens
;; Transfers tokens from sender to contract and sets up streaming parameters
(define-public (create-token-payment-stream 
  (recipient-address principal) 
  (token-contract <fungible-token-trait>) 
  (start-block uint) 
  (end-block uint) 
  (total-payment uint))
  (begin
    ;; Input validation
    (asserts! (not (is-eq tx-sender recipient-address)) ERR-SAME-SENDER-RECIPIENT)
    (asserts! (> end-block start-block) ERR-INVALID-TIME-RANGE)
    (asserts! (>= start-block block-height) ERR-INVALID-TIME-RANGE)
    (asserts! (> total-payment u0) ERR-INVALID-AMOUNT)
    
    ;; Lock tokens in the contract
    (asserts! (is-ok (contract-call? token-contract transfer 
                                    total-payment 
                                    tx-sender 
                                    (as-contract tx-sender) 
                                    none)) 
              ERR-INSUFFICIENT-BALANCE)
    
    ;; Create the new stream record
    (let ((current-stream-id (var-get next-stream-identifier))
          (token-principal-address (contract-of token-contract)))
      (map-set continuous-payment-streams 
        { stream-identifier: current-stream-id }
        {
          stream-creator: tx-sender,
          funds-recipient: recipient-address,
          token-contract: (some token-principal-address),
          payment-start-block: start-block,
          payment-end-block: end-block,
          total-stream-amount: total-payment,
          amount-already-withdrawn: u0,
          is-stream-cancelled: false
        }
      )
      
      ;; Increment the stream identifier counter
      (var-set next-stream-identifier (+ current-stream-id u1))
      
      (ok current-stream-id)
    )
  )
)

;; Allows recipients to withdraw available STX from their streams
;; Calculates and transfers the proportional amount based on elapsed blocks
(define-public (withdraw-available-stx (stream-identifier uint))
  (begin
    ;; Validate stream exists
    (asserts! (is-stream-identifier-valid stream-identifier) ERR-INVALID-STREAM-IDENTIFIER)
    
    (let (
      (stream-info (unwrap! (map-get? continuous-payment-streams { stream-identifier: stream-identifier }) ERR-STREAM-NOT-FOUND))
    )
      ;; Authorization and validation checks
      (asserts! (is-eq tx-sender (get funds-recipient stream-info)) ERR-UNAUTHORIZED-ACCESS)
      (asserts! (not (get is-stream-cancelled stream-info)) ERR-STREAM-ALREADY-CANCELLED)
      (asserts! (is-none (get token-contract stream-info)) ERR-UNAUTHORIZED-ACCESS)
      
      ;; Calculate and process withdrawal
      (let ((withdrawable-funds-result (calculate-withdrawable-amount stream-identifier)))
        (if (is-ok withdrawable-funds-result)
          (let ((withdrawable-amount (unwrap-panic withdrawable-funds-result)))
            ;; Ensure there are funds to withdraw
            (asserts! (> withdrawable-amount u0) ERR-NO-WITHDRAWABLE-FUNDS)
            
            ;; Transfer STX from contract to recipient
            (asserts! (is-ok (transfer-stx-safely withdrawable-amount (get funds-recipient stream-info))) 
                     ERR-INSUFFICIENT-BALANCE)
            
            ;; Update withdrawal tracking
            (map-set continuous-payment-streams
              { stream-identifier: stream-identifier }
              (merge stream-info { amount-already-withdrawn: (+ (get amount-already-withdrawn stream-info) withdrawable-amount) })
            )
            
            (ok withdrawable-amount)
          )
          withdrawable-funds-result
        )
      )
    )
  )
)

;; Allows recipients to withdraw available tokens from their streams
;; Calculates and transfers the proportional amount based on elapsed blocks
(define-public (withdraw-available-tokens (stream-identifier uint) (token-contract <fungible-token-trait>))
  (begin
    ;; Validate stream exists
    (asserts! (is-stream-identifier-valid stream-identifier) ERR-INVALID-STREAM-IDENTIFIER)
    
    (let (
      (stream-info (unwrap! (map-get? continuous-payment-streams { stream-identifier: stream-identifier }) ERR-STREAM-NOT-FOUND))
      (provided-token-address (contract-of token-contract))
    )
      ;; Authorization and validation checks
      (asserts! (is-eq tx-sender (get funds-recipient stream-info)) ERR-UNAUTHORIZED-ACCESS)
      (asserts! (not (get is-stream-cancelled stream-info)) ERR-STREAM-ALREADY-CANCELLED)
      
      ;; Verify token contract matches the stream
      (asserts! (is-some (get token-contract stream-info)) ERR-UNAUTHORIZED-ACCESS)
      (asserts! (is-eq (some provided-token-address) (get token-contract stream-info)) ERR-UNAUTHORIZED-ACCESS)
      
      ;; Calculate and process withdrawal
      (let ((withdrawable-funds-result (calculate-withdrawable-amount stream-identifier)))
        (if (is-ok withdrawable-funds-result)
          (let ((withdrawable-amount (unwrap-panic withdrawable-funds-result)))
            ;; Ensure there are funds to withdraw
            (asserts! (> withdrawable-amount u0) ERR-NO-WITHDRAWABLE-FUNDS)
            
            ;; Transfer tokens from contract to recipient
            (asserts! (is-ok (as-contract (contract-call? token-contract transfer 
                                                        withdrawable-amount 
                                                        (as-contract tx-sender) 
                                                        (get funds-recipient stream-info)
                                                        none))) 
                     ERR-INSUFFICIENT-BALANCE)
            
            ;; Update withdrawal tracking
            (map-set continuous-payment-streams
              { stream-identifier: stream-identifier }
              (merge stream-info { amount-already-withdrawn: (+ (get amount-already-withdrawn stream-info) withdrawable-amount) })
            )
            
            (ok withdrawable-amount)
          )
          withdrawable-funds-result
        )
      )
    )
  )
)

;; Allows stream creators to cancel STX streams and handle fund distribution
;; Sends earned funds to recipient and refunds remaining to creator
(define-public (cancel-stx-payment-stream (stream-identifier uint))
  (begin
    ;; Validate stream exists
    (asserts! (is-stream-identifier-valid stream-identifier) ERR-INVALID-STREAM-IDENTIFIER)
    
    (let (
      (stream-info (unwrap! (map-get? continuous-payment-streams { stream-identifier: stream-identifier }) ERR-STREAM-NOT-FOUND))
      (current-block-height block-height)
    )
      ;; Authorization checks
      (asserts! (is-eq tx-sender (get stream-creator stream-info)) ERR-UNAUTHORIZED-ACCESS)
      (asserts! (not (get is-stream-cancelled stream-info)) ERR-STREAM-ALREADY-CANCELLED)
      (asserts! (is-none (get token-contract stream-info)) ERR-UNAUTHORIZED-ACCESS)
      
      ;; Calculate final fund distribution
      (let (
        (stream-start (get payment-start-block stream-info))
        (stream-end (get payment-end-block stream-info))
        (total-amount (get total-stream-amount stream-info))
        (already-withdrawn (get amount-already-withdrawn stream-info))
        (recipient-address (get funds-recipient stream-info))
        (creator-address (get stream-creator stream-info))
        (total-duration (- stream-end stream-start))
        (elapsed-duration (- (get-smaller-value current-block-height stream-end) stream-start))
        (total-earned-amount (/ (* total-amount elapsed-duration) total-duration))
        (remaining-recipient-funds (- total-earned-amount already-withdrawn))
        (creator-refund-amount (- total-amount total-earned-amount))
      )
        ;; Send any remaining earned funds to recipient
        (if (> remaining-recipient-funds u0)
          (asserts! (is-ok (transfer-stx-safely remaining-recipient-funds recipient-address)) 
                   ERR-INSUFFICIENT-BALANCE)
          true
        )
        
        ;; Refund unearned funds to creator
        (if (> creator-refund-amount u0)
          (asserts! (is-ok (transfer-stx-safely creator-refund-amount creator-address)) 
                   ERR-INSUFFICIENT-BALANCE)
          true
        )
        
        ;; Mark stream as cancelled and update withdrawn amount
        (map-set continuous-payment-streams
          { stream-identifier: stream-identifier }
          (merge stream-info { 
            is-stream-cancelled: true,
            amount-already-withdrawn: (+ already-withdrawn remaining-recipient-funds)
          })
        )
        
        (ok true)
      )
    )
  )
)

;; Allows stream creators to cancel token streams and handle fund distribution
;; Sends earned tokens to recipient and refunds remaining to creator
(define-public (cancel-token-payment-stream (stream-identifier uint) (token-contract <fungible-token-trait>))
  (begin
    ;; Validate stream exists
    (asserts! (is-stream-identifier-valid stream-identifier) ERR-INVALID-STREAM-IDENTIFIER)
    
    (let (
      (stream-info (unwrap! (map-get? continuous-payment-streams { stream-identifier: stream-identifier }) ERR-STREAM-NOT-FOUND))
      (current-block-height block-height)
      (provided-token-address (contract-of token-contract))
    )
      ;; Authorization checks
      (asserts! (is-eq tx-sender (get stream-creator stream-info)) ERR-UNAUTHORIZED-ACCESS)
      (asserts! (not (get is-stream-cancelled stream-info)) ERR-STREAM-ALREADY-CANCELLED)
      
      ;; Verify token contract matches
      (asserts! (is-some (get token-contract stream-info)) ERR-UNAUTHORIZED-ACCESS)
      (asserts! (is-eq (some provided-token-address) (get token-contract stream-info)) ERR-UNAUTHORIZED-ACCESS)
      
      ;; Calculate final fund distribution
      (let (
        (stream-start (get payment-start-block stream-info))
        (stream-end (get payment-end-block stream-info))
        (total-amount (get total-stream-amount stream-info))
        (already-withdrawn (get amount-already-withdrawn stream-info))
        (recipient-address (get funds-recipient stream-info))
        (creator-address (get stream-creator stream-info))
        (total-duration (- stream-end stream-start))
        (elapsed-duration (- (get-smaller-value current-block-height stream-end) stream-start))
        (total-earned-amount (/ (* total-amount elapsed-duration) total-duration))
        (remaining-recipient-funds (- total-earned-amount already-withdrawn))
        (creator-refund-amount (- total-amount total-earned-amount))
      )
        ;; Send any remaining earned tokens to recipient
        (if (> remaining-recipient-funds u0)
          (asserts! (is-ok (as-contract (contract-call? token-contract transfer 
                                                      remaining-recipient-funds 
                                                      (as-contract tx-sender) 
                                                      recipient-address
                                                      none))) 
                   ERR-INSUFFICIENT-BALANCE)
          true
        )
        
        ;; Refund unearned tokens to creator
        (if (> creator-refund-amount u0)
          (asserts! (is-ok (as-contract (contract-call? token-contract transfer 
                                                       creator-refund-amount 
                                                       (as-contract tx-sender) 
                                                       creator-address
                                                       none))) 
                   ERR-INSUFFICIENT-BALANCE)
          true
        )
        
        ;; Mark stream as cancelled and update withdrawn amount
        (map-set continuous-payment-streams
          { stream-identifier: stream-identifier }
          (merge stream-info { 
            is-stream-cancelled: true,
            amount-already-withdrawn: (+ already-withdrawn remaining-recipient-funds)
          })
        )
        
        (ok true)
      )
    )
  )
)

;; Retrieves complete information about a specific payment stream
(define-read-only (get-payment-stream-info (stream-identifier uint))
  (begin
    ;; Validate stream exists
    (asserts! (is-stream-identifier-valid stream-identifier) ERR-INVALID-STREAM-IDENTIFIER)
    
    (match (map-get? continuous-payment-streams { stream-identifier: stream-identifier })
      stream-data (ok stream-data)
      ERR-STREAM-NOT-FOUND)
  )
)

;; Calculates how much money can currently be withdrawn from a stream
(define-read-only (get-withdrawable-balance (stream-identifier uint))
  (begin
    ;; Validate stream exists
    (asserts! (is-stream-identifier-valid stream-identifier) ERR-INVALID-STREAM-IDENTIFIER)
    
    (calculate-withdrawable-amount stream-identifier)
  )
)

;; Returns the current status of a payment stream
;; Possible statuses: "cancelled", "completed", "completed-with-balance", "active"
(define-read-only (get-payment-stream-status (stream-identifier uint))
  (begin
    ;; Validate stream exists
    (asserts! (is-stream-identifier-valid stream-identifier) ERR-INVALID-STREAM-IDENTIFIER)
    
    (let (
      (stream-info (unwrap! (map-get? continuous-payment-streams { stream-identifier: stream-identifier }) ERR-STREAM-NOT-FOUND))
      (current-block-height block-height)
    )
      (if (get is-stream-cancelled stream-info)
        (ok "cancelled")
        (if (>= current-block-height (get payment-end-block stream-info))
          (if (is-eq (get amount-already-withdrawn stream-info) (get total-stream-amount stream-info))
            (ok "completed")
            (ok "completed-with-balance")
          )
          (ok "active")
        )
      )
    )
  )
)