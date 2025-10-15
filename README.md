# InsurDAO - Decentralized Business Insurance

## Overview

InsurDAO is a community-driven, decentralized autonomous organization (DAO) that provides business insurance through collective risk pooling. Members contribute to insurance pools, vote on claims, and share both the risks and rewards of the insurance ecosystem.

## Core Concept

Traditional business insurance relies on centralized insurance companies that collect premiums, assess risks, and pay out claims. InsurDAO democratizes this process by:

- **Community Risk Pooling**: Businesses contribute to shared insurance pools
- **Democratic Claims Processing**: DAO members vote on claim validity and payouts
- **Transparent Operations**: All transactions and decisions are recorded on-chain
- **Profit Sharing**: Pool profits are distributed among contributing members

## Smart Contract Architecture

### 1. Insurance Pool Contract (`insurance-pool.clar`)

The main contract that handles:
- Pool creation and management
- Premium contributions from members
- Claim submissions and processing
- Fund distribution and payouts

**Key Features:**
- Multiple insurance pools for different business types
- Risk-based premium calculations
- Automated claim processing for approved claims
- Emergency fund reserves

### 2. DAO Governance Contract (`dao-governance.clar`)

Manages the decentralized decision-making process:
- Member registration and voting rights
- Proposal creation and voting mechanisms
- Claim approval/rejection voting
- Pool parameter adjustments

**Key Features:**
- Voting weight based on stake and participation
- Proposal lifecycle management
- Quorum requirements for decisions
- Time-locked voting periods

## How It Works

### For Business Owners (Insurance Seekers)

1. **Join the Pool**: Pay entrance fee and initial premium
2. **Submit Risk Profile**: Provide business information for risk assessment
3. **Pay Premiums**: Regular contributions to maintain coverage
4. **File Claims**: Submit claims when insured events occur
5. **Receive Payouts**: Get compensated for approved claims

### For Pool Members (Insurers)

1. **Contribute Capital**: Add funds to insurance pools
2. **Participate in Governance**: Vote on claims and pool parameters
3. **Earn Returns**: Receive share of pool profits
4. **Risk Management**: Help assess and price risks

### Claim Process

1. **Submission**: Business owner submits claim with evidence
2. **Review Period**: 7-day community review and discussion
3. **Voting**: DAO members vote on claim validity
4. **Execution**: Approved claims are automatically paid out
5. **Appeals**: Rejected claims can be appealed once

## Pool Economics

### Premium Calculation
```
Base Premium = (Coverage Amount × Risk Factor × Pool Utilization Rate)
Final Premium = Base Premium + Pool Management Fee
```

### Profit Distribution
- 70% - Pool contributors (proportional to stake)
- 20% - Reserve fund for large claims
- 10% - Protocol development fund

## Governance Structure

### Voting Rights
- **Stake Weight**: 60% based on contributed capital
- **Participation Weight**: 30% based on voting history
- **Reputation Weight**: 10% based on claim accuracy record

### Proposal Types
1. **Claim Decisions**: Approve/reject insurance claims
2. **Parameter Changes**: Adjust pool parameters (fees, rates, etc.)
3. **Pool Creation**: Launch new insurance categories
4. **Emergency Actions**: Handle crisis situations

## Security Features

- **Multi-signature Requirements**: Large payouts require multiple approvals
- **Time Locks**: Critical changes have mandatory waiting periods
- **Reserve Funds**: Emergency funds for catastrophic events
- **Audit Trail**: Complete transaction history on-chain

## Getting Started

### Prerequisites
- Stacks wallet with STX tokens
- Basic understanding of DAO governance
- Business registration documents (for coverage)

### Setup Process
1. Clone this repository
2. Install Clarinet: `npm install -g @hirosystems/clarinet`
3. Run tests: `clarinet test`
4. Deploy locally: `clarinet integrate`

### Contract Deployment
```bash
clarinet deploy --network testnet
```

## Contract Functions

### Insurance Pool Functions
- `create-pool()` - Create new insurance pool
- `contribute-to-pool()` - Add funds to existing pool
- `submit-claim()` - File insurance claim
- `process-claim()` - Execute approved claim payout

### Governance Functions  
- `register-member()` - Join DAO with voting rights
- `create-proposal()` - Submit new governance proposal
- `cast-vote()` - Vote on active proposals
- `execute-proposal()` - Execute approved proposal

## Risk Management

### Pool Diversification
- Geographic distribution limits
- Industry sector limits  
- Maximum single-entity exposure
- Correlation risk monitoring

### Reserve Requirements
- Minimum 20% reserve ratio
- Catastrophe fund for extreme events
- Reinsurance for large exposures
- Dynamic reserve adjustments

## Future Enhancements

- **Oracle Integration**: Real-time risk data feeds
- **Automated Claims**: IoT-triggered automatic payouts
- **Cross-Chain Support**: Multi-blockchain deployment
- **AI Risk Assessment**: Machine learning risk models
- **Parametric Insurance**: Weather/event-based coverage

## Contributing

We welcome contributions from the community:
1. Fork the repository
2. Create feature branch
3. Submit pull request
4. Participate in code review

## License

MIT License - see LICENSE file for details

## Disclaimer

This is experimental software. InsurDAO pools carry inherent risks including:
- Smart contract vulnerabilities
- Governance attacks
- Market volatility
- Regulatory changes

Participants should conduct their own risk assessment before contributing to pools.

## Contact

- GitHub: [InsurDAO Repository]
- Discord: [InsurDAO Community]
- Email: contact@insurdao.org

---

*Built with ❤️ on Stacks blockchain using Clarity smart contracts*