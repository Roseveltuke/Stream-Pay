# StreamPay: Continuous Payment Protocol

StreamPay is a decentralized streaming payment system that enables real-time financial flows on the Stacks blockchain. It allows for continuous, block-based payments perfect for salaries, subscriptions, vesting schedules, and any time-based payments.

## Features

- **Real-time Streaming Payments**: Payments flow continuously based on block progression
- **Multi-token Support**: Supports both STX and SIP-010 fungible tokens
- **Proportional Withdrawals**: Recipients can withdraw earned funds at any time
- **Stream Management**: Creators can cancel streams with automatic fund distribution
- **Secure Architecture**: Built-in access controls and validation mechanisms

## How It Works

StreamPay creates payment streams where funds are released proportionally over time based on Stacks block height. The system calculates withdrawable amounts using the formula:

```
Withdrawable Amount = (Total Amount × Blocks Elapsed) / Total Stream Duration
```

## Contract Functions

### Creating Streams

#### `create-stx-payment-stream`
Creates a new STX-based payment stream.

**Parameters:**
- `recipient-address` (principal): Address that will receive the streamed payments
- `start-block` (uint): Block height when payments begin
- `end-block` (uint): Block height when payments end
- `total-payment` (uint): Total amount of STX to be streamed

**Returns:** Stream identifier (uint)

#### `create-token-payment-stream`
Creates a new SIP-010 token-based payment stream.

**Parameters:**
- `recipient-address` (principal): Address that will receive the streamed payments
- `token-contract` (fungible-token-trait): The SIP-010 token contract to use
- `start-block` (uint): Block height when payments begin
- `end-block` (uint): Block height when payments end
- `total-payment` (uint): Total amount of tokens to be streamed

**Returns:** Stream identifier (uint)

### Withdrawing Funds

#### `withdraw-available-stx`
Allows recipients to withdraw available STX from their streams.

**Parameters:**
- `stream-identifier` (uint): The unique identifier of the stream

**Returns:** Amount withdrawn (uint)

#### `withdraw-available-tokens`
Allows recipients to withdraw available tokens from their streams.

**Parameters:**
- `stream-identifier` (uint): The unique identifier of the stream
- `token-contract` (fungible-token-trait): The token contract (must match stream)

**Returns:** Amount withdrawn (uint)

### Managing Streams

#### `cancel-stx-payment-stream`
Allows stream creators to cancel STX streams with automatic fund distribution.

**Parameters:**
- `stream-identifier` (uint): The unique identifier of the stream

**Returns:** Success confirmation (bool)

#### `cancel-token-payment-stream`
Allows stream creators to cancel token streams with automatic fund distribution.

**Parameters:**
- `stream-identifier` (uint): The unique identifier of the stream
- `token-contract` (fungible-token-trait): The token contract (must match stream)

**Returns:** Success confirmation (bool)

### Read-Only Functions

#### `get-payment-stream-info`
Retrieves complete information about a specific payment stream.

**Parameters:**
- `stream-identifier` (uint): The unique identifier of the stream

**Returns:** Stream data object containing all stream details

#### `get-withdrawable-balance`
Calculates how much money can currently be withdrawn from a stream.

**Parameters:**
- `stream-identifier` (uint): The unique identifier of the stream

**Returns:** Withdrawable amount (uint)

#### `get-payment-stream-status`
Returns the current status of a payment stream.

**Parameters:**
- `stream-identifier` (uint): The unique identifier of the stream

**Returns:** Stream status string:
- `"active"`: Stream is currently running
- `"completed"`: Stream finished and all funds withdrawn
- `"completed-with-balance"`: Stream finished but funds remain
- `"cancelled"`: Stream was cancelled by creator

## Stream Data Structure

Each stream contains the following information:

```clarity
{
  stream-creator: principal,           // Address that created the stream
  funds-recipient: principal,          // Address receiving the payments
  token-contract: (optional principal), // Token contract (none for STX)
  payment-start-block: uint,           // Starting block height
  payment-end-block: uint,             // Ending block height
  total-stream-amount: uint,           // Total amount being streamed
  amount-already-withdrawn: uint,      // Amount withdrawn so far
  is-stream-cancelled: bool            // Cancellation status
}
```

## Error Codes

- `ERR-UNAUTHORIZED-ACCESS (100)`: Caller lacks permission for this operation
- `ERR-STREAM-NOT-FOUND (101)`: Stream identifier does not exist
- `ERR-STREAM-ALREADY-CANCELLED (102)`: Stream has been cancelled
- `ERR-INSUFFICIENT-BALANCE (103)`: Insufficient funds for operation
- `ERR-INVALID-TIME-RANGE (104)`: Invalid start/end block configuration
- `ERR-INVALID-AMOUNT (105)`: Invalid payment amount
- `ERR-STREAM-COMPLETED (106)`: Stream has already completed
- `ERR-NO-WITHDRAWABLE-FUNDS (107)`: No funds available for withdrawal
- `ERR-SAME-SENDER-RECIPIENT (108)`: Creator and recipient cannot be the same
- `ERR-ZERO-TRANSFER-AMOUNT (109)`: Cannot transfer zero amount
- `ERR-INVALID-STREAM-IDENTIFIER (110)`: Stream identifier is invalid

## Usage Examples

### Creating an STX Stream
```clarity
;; Create a 1000 STX stream from block 1000 to 2000
(contract-call? .streampay create-stx-payment-stream 
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7  ; recipient
  u1000   ; start block
  u2000   ; end block  
  u1000000000) ; 1000 STX (in micro-STX)
```

### Withdrawing from a Stream
```clarity
;; Withdraw available STX from stream #1
(contract-call? .streampay withdraw-available-stx u1)
```

### Checking Stream Status
```clarity
;; Get current withdrawable balance for stream #1
(contract-call? .streampay get-withdrawable-balance u1)

;; Get full stream information
(contract-call? .streampay get-payment-stream-info u1)
```

## Security Considerations

- Only stream creators can cancel streams
- Only recipients can withdraw from streams
- Token contracts must match exactly for token operations
- All time validations prevent invalid stream configurations
- Funds are locked in the contract until withdrawal or cancellation

## Dependencies

- **SIP-010 Trait**: Required for custom token support
- **Stacks Blockchain**: Uses block height for time-based calculations