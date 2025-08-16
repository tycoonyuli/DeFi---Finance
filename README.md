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

⚡ **Liquidation System**
- Automatic liquidation for overdue loans
- Health ratio monitoring
- Batch liquidation for multiple loans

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

### 6. 📊 View User Dashboard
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

## 🔧 Key Functions

### Core Operations
- `deposit-collateral` - Add STX collateral to your account
- `withdraw-collateral` - Remove unused collateral
- `create-loan-request` - Request a loan against collateral
- `approve-loan` - Approve pending loan (owner only)
- `repay-loan` - Full loan repayment with interest
- `partial-repayment` - Make partial payments toward loan

### Advanced Features  
- `liquidate-loan` - Liquidate overdue/unhealthy loans
- `extend-loan` - Extend loan duration for fee
- `force-liquidate` - Emergency liquidation when health < threshold
- `batch-liquidate-overdue-loans` - Bulk liquidation operation

### Read-Only Functions
- `get-loan` - Retrieve loan details
- `get-user-collateral` - Check user's collateral balance
- `get-loan-health` - Calculate loan health ratio
- `get-platform-stats` - Platform-wide statistics
- `get-user-dashboard` - Comprehensive user info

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
- **Liquidation mechanisms** for bad debt prevention
- **Partial payments** and loan extensions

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

## ⚠️ Risk Considerations

- Always maintain sufficient collateral ratios
- Monitor loan health to avoid liquidation
- Understand interest accrual over time
- Plan repayment within loan duration

Built with ❤️ for DeFi education and experimentation! 🚀
