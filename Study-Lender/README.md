# Student Loan Smart Contract

A comprehensive decentralized lending platform for educational loans built on the Stacks blockchain using Clarity smart contract language.

## Overview

This smart contract provides a complete student loan management system that allows students to apply for educational loans, authorized lenders to approve and fund loans, and borrowers to make payments with full transparency and automated tracking.

## Features

- **Loan Application System**: Students can apply for loans with customizable terms
- **Authorization Management**: Contract owner can authorize trusted lenders
- **Payment Processing**: Automated payment tracking and loan status updates
- **Interest Calculation**: Flexible interest rate system with basis points
- **Payment History**: Complete transaction history for all loans
- **Default Management**: Administrative functions for handling loan defaults
- **Emergency Controls**: Contract pause functionality and emergency withdrawals

## Contract Architecture

### Core Components

1. **Loan Management**: Creation, approval, and tracking of educational loans
2. **Payment System**: Monthly payment processing with automatic balance updates
3. **Authorization Layer**: Lender authorization with spending limits
4. **Administrative Controls**: Owner-only functions for contract management

### Data Structures

- **Loans Map**: Primary loan data storage
- **Borrower Loans Map**: Links borrowers to their loan IDs
- **Payment History Map**: Complete payment transaction records
- **Authorized Lenders Map**: Approved lenders and their limits

## Usage

### For Students (Loan Applicants)

#### Apply for a Loan
```clarity
(apply-for-loan amount term-months school program interest-rate-override)
```

Parameters:
- `amount`: Loan amount in microSTX (minimum 1 STX, maximum 100,000 STX)
- `term-months`: Loan term in months (6-120 months)
- `school`: Educational institution name (max 100 characters)
- `program`: Academic program name (max 100 characters)
- `interest-rate-override`: Optional custom interest rate (100-2000 basis points)

#### Make a Payment
```clarity
(make-payment loan-id payment-amount)
```

Parameters:
- `loan-id`: Unique loan identifier
- `payment-amount`: Payment amount in microSTX (must be >= monthly payment)

### For Authorized Lenders

#### Approve a Loan
```clarity
(approve-loan loan-id)
```

Transfers the loan amount to the borrower and activates the loan.

### For Contract Owner

#### Authorize a Lender
```clarity
(authorize-lender lender-principal max-loan-amount)
```

#### Revoke Lender Authorization
```clarity
(revoke-lender lender-principal)
```

#### Manage Contract Settings
```clarity
(pause-contract)
(unpause-contract)
(update-loan-limits min-amount max-amount)
(update-default-interest-rate new-rate)
```

## Loan Status Types

- **PENDING (0)**: Loan application submitted, awaiting approval
- **ACTIVE (1)**: Loan approved and disbursed, payments ongoing
- **REPAID (2)**: Loan fully paid off
- **DEFAULTED (3)**: Loan marked as defaulted by contract owner
- **CANCELLED (4)**: Loan application cancelled

## Interest Rate System

Interest rates are expressed in basis points:
- 100 basis points = 1%
- 500 basis points = 5% (default rate)
- Valid range: 100-2000 basis points (1%-20%)

Interest is calculated as simple interest over the loan term:
```
Total Interest = (Principal × Interest Rate × Term in Months) / 1200
Monthly Payment = (Principal + Total Interest) / Term in Months
```

## Read-Only Functions

### Loan Information
- `get-loan(loan-id)`: Retrieve complete loan details
- `get-borrower-loans(borrower)`: Get all loan IDs for a borrower
- `get-remaining-balance(loan-id)`: Calculate remaining loan balance
- `is-loan-overdue(loan-id)`: Check if loan payment is overdue

### Payment Information
- `get-payment-history(loan-id, payment-id)`: Retrieve specific payment details
- `get-loan-payment-count(loan-id)`: Get total number of payments made

### Contract Statistics
- `get-contract-stats()`: Overall contract metrics
- `get-contract-balance()`: Current contract STX balance

### Utility Functions
- `calculate-loan-details(amount, term-months, interest-rate)`: Preview loan terms
- `is-authorized-lender(lender)`: Check lender authorization status
- `loan-exists(loan-id)`: Verify loan existence

## Error Codes

| Code | Error | Description |
|------|-------|-------------|
| 100 | err-owner-only | Function restricted to contract owner |
| 101 | err-not-found | Loan or entity not found |
| 102 | err-unauthorized | Caller not authorized for this action |
| 103 | err-loan-exists | Loan already exists |
| 104 | err-insufficient-funds | Insufficient balance for operation |
| 105 | err-payment-too-small | Payment below minimum required |
| 106 | err-loan-not-active | Loan is not in active status |
| 107 | err-loan-defaulted | Loan has been marked as defaulted |
| 108 | err-invalid-amount | Invalid amount specified |
| 109 | err-invalid-term | Invalid loan term |
| 110 | err-invalid-rate | Invalid interest rate |
| 111 | err-loan-already-paid | Loan is already fully paid |
| 112 | err-early-payment | Payment made too early |
| 113 | err-invalid-principal | Invalid principal address |
| 114 | err-list-overflow | Too many items in list |
| 115 | err-contract-paused | Contract is currently paused |

## Security Features

### Input Validation
- Principal address validation
- Amount range checking
- String length validation
- Loan term and interest rate bounds checking

### Access Control
- Owner-only administrative functions
- Borrower-specific payment functions
- Authorized lender restrictions

### Emergency Controls
- Contract pause/unpause functionality
- Emergency withdrawal for contract owner
- Loan default marking capability

## Deployment Configuration

### Default Settings
- Minimum loan amount: 1 STX (1,000,000 microSTX)
- Maximum loan amount: 100,000 STX (100,000,000,000 microSTX)
- Default interest rate: 5% (500 basis points)
- Maximum borrower loans: 50 per address
- Maximum lender limit: 1,000,000 STX

### Block Time Assumptions
- Approximately 144 blocks per month (10-minute block times)
- Due dates calculated based on block height

## Integration Examples

### Frontend Integration
```javascript
// Apply for a loan
const loanApplication = await contractCall({
  contractAddress: 'contract-address',
  contractName: 'student-loan',
  functionName: 'apply-for-loan',
  functionArgs: [
    uintCV(5000000000), // 5000 STX
    uintCV(24), // 24 months
    stringAsciiCV("University of Technology"),
    stringAsciiCV("Computer Science"),
    noneCV() // Use default interest rate
  ]
});

// Make a payment
const payment = await contractCall({
  contractAddress: 'contract-address',
  contractName: 'student-loan',
  functionName: 'make-payment',
  functionArgs: [
    uintCV(1), // loan ID
    uintCV(250000000) // payment amount
  ]
});
```

## Development and Testing

### Prerequisites
- Stacks blockchain development environment
- Clarity CLI tools
- Test STX tokens for development

### Testing Considerations
- Test all loan status transitions
- Verify interest calculations
- Test authorization controls
- Validate input sanitization
- Test emergency functions