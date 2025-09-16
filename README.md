# 🏦 DeFi Finance - Loan & Collateral Management

A decentralized finance smart contract built on Stacks blockchain that enables secure loan agreements with collateral management, perfect for learning DeFi concepts! 💰

## ✨ Features

🔐 **Collateral Management**
- Deposit and withdraw STX as collateral
- Real-time collateral balance tracking
- Automated collateral requirements validation

💸 **Loan Operations** 
- Create loan requests with automatic collateral checks
- Approve loans (contract owner only)
- Full and partial loan repayments
- Loan extension capabilities

⚡ **Auction-Based Liquidation System**
- Competitive bidding on liquidated collateral
- Automatic liquidation triggers auctions instead of direct transfer
- Better price discovery and borrower protection
- Automatic bid refund system for outbid participants

📊 **Analytics & Monitoring**
- User dashboard with collateral and loan info
- Platform statistics and metrics
- Loan health ratio calculations

## 🚀 Quick Start

### Prerequisites
- Clarinet CLI installed
- Stacks wallet setup

### Deployment
```bash
clarinet deploy
```

## 📖 Usage Guide

### 1. 💰 Deposit Collateral
```clarity
(contract-call? .defi-finance deposit-collateral u1000000)
```

### 2. 📋 Create Loan Request
```clarity
(contract-call? .defi-finance create-loan-request u500000)
```

### 3. ✅ Approve Loan (Owner Only)
```clarity
(contract-call? .defi-finance approve-loan u1)
```

### 4. 💳 Repay Loan
```clarity
(contract-call? .defi-finance repay-loan u1 u550000)
```

### 5. 🔍 Check Loan Details
```clarity
(contract-call? .defi-finance get-loan u1)
```

### 6. 🏛️ Participate in Auctions
```clarity
(contract-call? .defi-finance place-bid u1 u600000)
(contract-call? .defi-finance finalize-auction u1)
(contract-call? .defi-finance claim-bid-refund)
```

### 7. 📊 View User Dashboard
```clarity
(contract-call? .defi-finance get-user-dashboard 'SP1ABC...)
```

## ⚙️ Contract Parameters

| Parameter | Value | Description |
|-----------|-------|-------------|
| 🎯 Collateral Ratio | 150% | Required collateral as % of loan amount |
| 📈 Interest Rate | 10% | Annual interest rate |
| ⏰ Loan Duration | 144 blocks | Default loan period (~24 hours) |
| 🚨 Liquidation Threshold | 120% | Health ratio trigger for liquidation |
| 🏛️ Auction Duration | 72 blocks | Duration for liquidation auctions (~12 hours) |
| 💰 Min Bid Increment | 1000 | Minimum increase required for new bids |

## 🔧 Key Functions

### Core Operations
- `deposit-collateral` - Add STX collateral to your account
- `withdraw-collateral` - Remove unused collateral
- `create-loan-request` - Request a loan against collateral
- `approve-loan` - Approve pending loan (owner only)
- `repay-loan` - Full loan repayment with interest
- `partial-repayment` - Make partial payments toward loan

### Advanced Features  
- `liquidate-loan` - Start auction for overdue/unhealthy loans
- `extend-loan` - Extend loan duration for fee
- `force-liquidate` - Emergency liquidation when health < threshold
- `batch-liquidate-overdue-loans` - Bulk liquidation operation

### Auction System
- `place-bid` - Bid on liquidated collateral in active auctions
- `finalize-auction` - Complete auction and distribute proceeds
- `claim-bid-refund` - Claim refunds for outbid amounts

### Read-Only Functions
- `get-loan` - Retrieve loan details
- `get-user-collateral` - Check user's collateral balance
- `get-loan-health` - Calculate loan health ratio
- `get-platform-stats` - Platform-wide statistics
- `get-user-dashboard` - Comprehensive user info
- `get-auction` - View auction details and current bids
- `get-pending-refund` - Check available bid refunds

## 🛡️ Security Features

- ✅ Owner-only administrative functions
- ✅ Collateral requirement validation
- ✅ Automatic liquidation protection
- ✅ Balance and authorization checks
- ✅ Emergency withdrawal capability

## 🎓 Educational Value

This contract demonstrates key DeFi concepts:
- **Over-collateralization** for loan security
- **Health ratios** for risk management  
- **Interest calculation** and time-based fees
- **Auction-based liquidation** for fair price discovery
- **Partial payments** and loan extensions
- **Competitive bidding** and automated refund systems

Perfect for understanding how traditional banking concepts translate to blockchain! 🌐

## 🔬 Testing

Run the test suite:
```bash
clarinet test
```

Check contract deployment:
```bash
clarinet check
```

## 📈 Example Workflow

1. 💰 User deposits 1000 STX as collateral
2. 📋 User requests 600 STX loan (within 150% ratio)
3. ✅ Contract owner approves the loan
4. 💸 User receives 600 STX, owes 660 STX (10% interest)
5. 💳 User repays 660 STX to close loan
6. 🔓 Collateral is released back to user

### 🏛️ Auction Example (Liquidation Scenario)
1. 🚨 Loan becomes eligible for liquidation
2. 🏛️ Auction starts automatically (72 blocks duration)
3. 💰 Multiple users bid on the 1000 STX collateral
4. 🏆 Highest bidder (e.g., 700 STX) wins the auction
5. 💵 Lender receives 660 STX (covering debt + interest)
6. 💸 Original borrower receives 40 STX surplus
7. 🔄 Losing bidders can claim their bid refunds

## ⚠️ Risk Considerations

- Always maintain sufficient collateral ratios
- Monitor loan health to avoid liquidation
- Understand interest accrual over time
- Plan repayment within loan duration

Built with ❤️ for DeFi education and experimentation! 🚀
