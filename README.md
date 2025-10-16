
## Overview

EduBuild is a decentralized crowdfunding platform built on Stacks blockchain that enables communities to fund educational infrastructure projects through tokenization. Schools can submit infrastructure projects (like new libraries, computer labs, playgrounds, etc.), and the community can contribute STX tokens to fund these initiatives.

## Key Features

### 🎯 Core Functionality
- **Project Creation**: Schools can submit infrastructure projects with funding goals
- **Tokenized Crowdfunding**: Community members contribute STX tokens to projects
- **Milestone Tracking**: Projects can be broken down into fundable milestones
- **Transparent Fund Management**: All contributions and withdrawals are recorded on-chain
- **Refund Mechanism**: Automatic refunds if projects don't meet funding goals
- **Project Status Tracking**: Real-time project progress and completion status

### 📊 Smart Contract Architecture

#### 1. Project Manager Contract (`project-manager.clar`)
- Create and manage educational infrastructure projects
- Set funding goals and deadlines
- Track project milestones and completion status
- Handle project approval and verification

#### 2. Funding Pool Contract (`funding-pool.clar`)
- Manage community contributions to projects
- Handle STX token deposits and withdrawals
- Implement refund logic for failed projects
- Track contributor balances and rewards

## Technical Specifications

### Data Structures

#### Project Structure
```clarity
{
  project-id: uint,
  creator: principal,
  title: (string-utf8 100),
  description: (string-utf8 500),
  school-name: (string-utf8 100),
  funding-goal: uint,
  current-funding: uint,
  deadline: uint,
  status: (string-ascii 20),
  created-at: uint,
  milestones-completed: uint,
  total-milestones: uint
}
```

#### Contribution Structure
```clarity
{
  contributor: principal,
  project-id: uint,
  amount: uint,
  timestamp: uint,
  refunded: bool
}
```

### Key Functions

#### Project Manager
- `create-project`: Submit new educational infrastructure project
- `update-project-status`: Update project completion status
- `approve-project`: Admin function to approve projects
- `complete-milestone`: Mark project milestones as complete
- `get-project-info`: Retrieve project details

#### Funding Pool
- `contribute-to-project`: Make STX contributions to projects
- `withdraw-funds`: Project creators withdraw approved funds
- `request-refund`: Contributors request refunds for failed projects
- `get-contribution-info`: View contribution history

## Usage Examples

### Creating a New Project
```clarity
(contract-call? .project-manager create-project
  u1 ;; project-id
  "New Computer Lab" ;; title
  "Building a state-of-the-art computer lab with 30 workstations for students to learn programming and digital literacy" ;; description
  "Roosevelt Elementary" ;; school-name
  u1000000 ;; funding-goal (10,000 STX in micro-STX)
  u2630000 ;; deadline (block height)
  u3 ;; total-milestones
)
```

### Contributing to a Project
```clarity
(contract-call? .funding-pool contribute-to-project
  u1 ;; project-id
  u100000 ;; amount (1,000 STX in micro-STX)
)
```

### Withdrawing Funds (Project Creator)
```clarity
(contract-call? .funding-pool withdraw-funds
  u1 ;; project-id
  u500000 ;; amount to withdraw
)
```

## Security Features

- **Access Controls**: Only authorized schools can create projects
- **Fund Safety**: Contributed funds are locked until project milestones are met
- **Refund Protection**: Automatic refunds if projects fail to meet goals
- **Transparency**: All transactions are recorded and verifiable on-chain

## Development Status

- ✅ Core contract architecture
- ✅ Project creation and management
- ✅ Contribution and funding mechanisms
- ✅ Refund and withdrawal systems
- ✅ Milestone tracking
- ✅ Security measures and access controls

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js and npm
- Basic understanding of Clarity smart contracts

### Installation
```bash
git clone <repository-url>
cd edu-build
npm install
```

### Testing
```bash
clarinet check
clarinet test
```

### Deployment
```bash
clarinet integrate
```

## Contributing

We welcome contributions to improve EduBuild! Please read our contributing guidelines and submit pull requests for any improvements.

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Contact

For questions and support, please open an issue on GitHub or contact the development team.

---

**Building the future of education, one project at a time! 🚀**