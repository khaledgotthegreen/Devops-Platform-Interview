# Enterprise Multi-Cloud Network Architecture & Security Specification

**Document Path:** `docs/network-design.md`  
**Classification:** Enterprise Infrastructure Design Specification  
**Target Topology:** Private Cross-Cloud Hybrid (AWS us-east-1 ↔ Azure westeurope)  
**Security Baseline:** Zero Public Exposure (RFC 1918 Private Overlay)  
**Author:** Cloud Infrastructure & Platform Engineering Team  

---

## 1. Executive Summary & Architecture Strategy

This specification defines the multi-cloud network architecture connecting a Frontend application tier deployed on AWS Elastic Kubernetes Service (EKS) in `us-east-1` to a Backend API tier running on Azure Kubernetes Service (AKS) in `westeurope`, backed by a managed Azure Database for PostgreSQL instance.

### 1.1 Core Strategic Directives
* **Strict RFC 1918 Isolation:** Control planes, worker nodes, application pods, load balancers, and database instances reside strictly within private IP space. No public IPv4/IPv6 endpoints or internet-facing listeners are exposed.
* **Controlled Egress Perimeter:** Outbound traffic required for node OS patches, container image pulls, and cloud API endpoints is strictly funneled through managed NAT Gateways paired with Layer 7 domain-filtering firewalls.
* **High-Performance Backbone Interconnect:** Cross-cloud data exchange is routed through an encrypted Site-to-Site IPsec VPN tunnel driven by dynamic Border Gateway Protocol (BGP) over AWS Transit Gateway and Azure Virtual Network Gateway.
* **Dual-Layer Cryptographic Enclosure:** Data in transit is protected via Layer 3 IPsec hardware-accelerated encryption across the backbone, complemented by mandatory Layer 7 Mutual TLS (mTLS 1.3) with strict client certificate verification at service perimeters.
* **Zero-Trust Identity Federation:** Database credentials and API keys are dynamically issued and injected at container runtime using Microsoft Entra Workload Identity and the Secrets Store CSI Driver, eliminating long-lived or static secrets.

---

## 2. Network Topology & IP Address Management (IPAM)

To guarantee conflict-free, non-overlapping routing across multi-cloud boundaries, the enterprise address space uses disjoint allocations from the `10.0.0.0/8` private block.

### 2.1 Complete IPAM Subnet Allocation Matrix

| Cloud Provider | Infrastructure Component | Subnet CIDR Block | Usable IPs | Primary Function & Allocation Notes |
| :--- | :--- | :--- | :--- | :--- |
| **AWS (`us-east-1`)** | VPC Primary CIDR | `10.100.0.0/16` | 65,536 | Supernet envelope for AWS cloud footprint |
| | EKS Pod Subnet A (AZ-1) | `10.100.0.0/19` | 8,187 | AWS VPC CNI direct secondary IP allocation |
| | EKS Pod Subnet B (AZ-2) | `10.100.32.0/19` | 8,187 | AWS VPC CNI direct secondary IP allocation |
| | Worker Node Subnet | `10.100.64.0/24` | 251 | Private EC2 Node primary Elastic Network Interfaces |
| | Ingress Subnet | `10.100.70.0/24` | 251 | Internal Application Load Balancer (ALB) endpoints |
| | Egress Subnet | `10.100.80.0/24` | 251 | Managed AWS NAT Gateways (Outbound only) |
| **Azure (`westeurope`)**| VNet Primary CIDR | `10.200.0.0/16` | 65,536 | Supernet envelope for Azure cloud footprint |
| | AKS Node & Pod Subnet | `10.200.64.0/24` | 251 | Azure CNI overlay subnet for worker nodes & pods |
| | Ingress Subnet | `10.200.68.0/24` | 251 | Azure Internal Load Balancer (ILB) frontend endpoints |
| | Database Delegated Subnet | `10.200.70.0/28` | 11 | Azure Private Link / Private Endpoint for PostgreSQL |
| | GatewaySubnet | `10.200.254.0/27` | 27 | Reserved subnet for Azure Virtual Network Gateway |
| **Interconnect** | BGP Point-to-Point Link | `169.254.21.0/30` | 2 | Link-local address space for IPsec tunnel BGP peering |

---

## 3. Cross-Cloud Interconnect & Transport Layer Architecture

```text
+-----------------------------------------------------------------------------------+
| AWS Region (us-east-1)                                                            |
|                                                                                   |
|  [ EKS Pods ] ----> [ Subnet Route Table ]                                         |
|                           │                                                       |
|                           ▼                                                       |
|               [ AWS Transit Gateway ] (ASN: 64512)                                |
+---------------------------│-------------------------------------------------------+
                            │
                            │  IPsec IKEv2 / BGP Tunnel (AES-256-GCM)
                            │  Tunnel Interface: 169.254.21.0/30
                            ▼
+-----------------------------------------------------------------------------------+
| Azure Region (westeurope)                                                         |
|                                                                                   |
|            [ Azure VPN Gateway ] (ASN: 65515)                                     |
|                           │                                                       |
|                           ▼                                                       |
|              [ VNet Route Table ] ----> [ AKS ILB ] ----> [ AKS Backend Pods ]    |
+-----------------------------------------------------------------------------------+
```

### 3.1 IPsec Tunnel Cryptographic Specifications
* **IKE Phase 1 Parameters:**
  * **Protocol:** IKEv2
  * **Encryption Algorithm:** AES-256-GCM (256-bit key length)
  * **Integrity Hashing:** SHA-384
  * **Diffie-Hellman Group:** Group 14 (2048-bit MODP)
  * **Authentication Strategy:** Digital Certificates (`authenticationMethod: Certificate`) signed by the Enterprise Internal PKI Root CA. Certificate-based authentication is enforced to ensure programmatic key lifecycle rotation and device-level identity verification. *(Note: Pre-Shared Keys with 32+ character entropy are restricted strictly to ephemeral sandbox environments).*
* **IPsec Phase 2 (SA) Parameters:**
  * **Encapsulation:** Encapsulating Security Payload (ESP) in Tunnel Mode
  * **Encryption Algorithm:** AES-256-GCM
  * **Perfect Forward Secrecy (PFS):** DH Group 14
  * **Lifetime:** 3600 seconds (1 hour) with automatic renegotiation

### 3.2 Dynamic Routing & MTU/MSS Clamping
* **Border Gateway Protocol (BGP):**
  * **AWS ASN:** `64512` | **Azure ASN:** `65515`
  * BGP Keepalive Interval: 10s | Hold Time: 30s
  * Automatic prefix propagation ensures dynamic failover across redundant IPsec tunnels without manual route table manipulation.
* **MTU / MSS Optimization:**
  * To prevent IP fragmentation across encapsulated IPsec headers, maximum transmission unit (MTU) on cross-cloud interfaces is clamped to **1380 bytes**, with TCP Maximum Segment Size (MSS) set to **1340 bytes**.

### 3.3 Infrastructure as Code (Terraform) & CI/CD Abstraction

* **Terraform Subnet Mapping:**
  * **Azure AKS CNI Integration:** The AKS cluster is declared via `azurerm_kubernetes_cluster` with `vnet_subnet_id` attached to `10.200.64.0/24`. Kubernetes `service_cidr` is explicitly set to `172.16.0.0/16` to eliminate any routing collision with AWS VPC CIDRs.
  * **AWS EKS VPC CNI Binding:** Secondary IP allocation (`10.100.0.0/19`) is managed via the `aws-vpc-cni` driver declared in Terraform to prevent pod IP exhaustion across Availability Zones.
* **CI/CD Pipeline Connectivity:**
  * **Private Deployment Agents:** Pipeline runners operate inside `10.200.64.0/24` (Azure) and `10.100.64.0/24` (AWS). kubectl deployments run via private API endpoints across the IPsec backbone, requiring zero open inbound ports to the internet.
---

## 4. Cross-Cloud DNS Architecture & Resolution Strategy

Resolution of internal zone names across cloud boundaries must occur securely without querying public authoritative DNS resolvers.

```text
[ EKS Pod ] ──(Lookup: api.internal.azure)──► [ AWS Route 53 Outbound Endpoint ]
                                                            │
                                                            │ (Tunnel via TGW)
                                                            ▼
[ Azure Private Endpoint ] ◄── [ Azure Private DNS ] ◄── [ Azure DNS Resolver ]
```

### 4.1 Resolution Execution Sequence
1. **Query Initiation:** An EKS Frontend pod issues a query for `api.internal.azure`.
2. **Local Interception:** The local VPC DNS resolver (`169.254.169.253`) evaluates the request against active Route 53 Resolver Rules.
3. **Outbound Rule Match & ENI Placement Rationale:** The conditional forwarding rule matching `*.internal.azure` directs queries to the AWS Route 53 Outbound Endpoint (`10.100.64.53`).  
   * **Mandatory Placement Requirement:** The Route 53 Outbound Endpoint ENI must be provisioned directly within the **EKS VPC Worker Node Subnet (`10.100.64.0/24`)**. Local in-VPC placement ensures that DNS requests are captured at the source subnet boundary, preventing plaintext internal queries from routing over intermediate VPC hops prior to entering the encrypted Transit Gateway tunnel.
4. **Cross-Cloud Transit:** Traffic is encapsulated over the TGW IPsec link to the Azure Private DNS Resolver Inbound Endpoint (`10.200.254.100`).
5. **Final Endpoint Resolution:** Azure Private DNS resolves `api.internal.azure` to the Azure Internal Load Balancer IP (`10.200.68.10`). Database queries for `db.postgres.database.azure.com` resolve locally to `10.200.70.5`.

---

## 5. End-to-End Packet Lifecycle & Security Traversal

### Step 1: Ingress to EKS Frontend (AWS Domain)
1. Corporate user authenticates via Enterprise VPN/DirectConnect, sending an HTTPS request to `https://app.internal.domain`.
2. Traffic hits the AWS Internal Application Load Balancer (ALB) at `10.100.70.15`.
3. ALB terminates TLS 1.3, evaluates path routing rules, and forwards plaintext HTTP/2 frames to the NGINX Ingress Controller in the EKS cluster (`10.100.64.10`).
4. NGINX Ingress routes the packet to the destination EKS Frontend Pod (`10.100.0.45`).

### Step 2: Cross-Cloud API Call (AWS ──> Azure)
1. The Frontend Pod prepares an API request targeted at `https://api.internal.azure/v1/data`.
2. **Routing:** Node kernel checks local routing table; `10.200.0.0/16` targets the Transit Gateway ENI (`tgw-attach-xxx`).
3. **Encapsulation:** AWS TGW encrypts the packet via IPsec ESP (AES-256-GCM) and pushes it out through tunnel interface `169.254.21.1`.
4. **Decryption:** Azure VPN Gateway decrypts the packet on `169.254.21.2` and injects it onto the Azure VNet backbone.
5. **Load Balancing & Validation:** The packet reaches Azure Internal Load Balancer (`10.200.68.10`) and forwards to the AKS Ingress Controller.
6. **Authentication Checks:** The AKS ingress layer verifies the client certificate via mTLS and validates the JWT Bearer Token attached in the HTTP `Authorization` header against Microsoft Entra ID.
7. Traffic lands on the backend AKS API Pod (`10.200.64.88`).

### Step 3: Backend to Managed PostgreSQL (Azure Internal)
1. The Backend Pod authenticates via Workload Identity to request database access credentials.
2. The pod opens a TCP socket to `10.200.70.5:5432` traversing Azure Private Link.
3. PostgreSQL processes the query; public network access on the database is strictly set to `Disabled`.

---

## 6. Azure Key Vault & Workload Identity Integration Workflow

To enforce zero hardcoded credentials, workloads retrieve short-lived secrets dynamically at container startup.

```text
[ AKS Pod (ServiceAccount) ] ──1. OIDC SA Token──► [ Microsoft Entra ID ]
          │                                               │
          │                                               │ 2. Issues Entra Access Token
          ▼                                               ▼
[ Azure Key Vault ] ◄──3. Fetch Connection String─────────┘
          │
          │ 4. Mount Volume (Secrets Store CSI Driver)
          ▼
[ Pod Application Layer ] ──5. TLS 1.3 / Port 5432──► [ Azure PostgreSQL Endpoint ]
```

### 6.1 Authentication & Secret Injection Mechanics
1. **OIDC Identity Binding:** The Kubernetes ServiceAccount (`backend-api-sa`) in the AKS `production` namespace is linked via federated credential trust to an Azure User-Assigned Managed Identity (`id-aks-backend`).
2. **RBAC Scope:** The Managed Identity is bound strictly to the `Key Vault Secrets User` role scoped specifically to `kv-backend-prod`.
3. **CSI Driver Execution:** On pod creation, the **Secrets Store CSI Driver** presents the pod's signed OIDC JWT token to Entra ID, exchanges it for an Azure OAuth2 access token, retrieves `db-connection-string` from Key Vault, and mounts it into the pod container as a tmpfs volume.
4. **Audit Enforcement:** Access attempts generate real-time audit records in Azure Monitor Diagnostic Logs.

---

## 7. Security Controls, Defense Matrix & Network Policies

```text
┌─────────────────────────────────────────────────────────────────────────────┐
│                       DEFENSE-IN-DEPTH MATRIX                               │
├──────────────────────────┬──────────────────────────────────────────────────┤
│ Network Boundary Isolation│ Non-routable Private IPv4 (RFC 1918)             │
│ Layer 3 Transport Security│ Hardware-Accelerated IPsec IKEv2 (AES-256-GCM)   │
│ Layer 7 Application Auth │ Mutual TLS (mTLS 1.3) + JWT Bearer Tokens       │
│ Identity Architecture    │ Microsoft Entra Workload ID (OIDC Federated)     │
│ Runtime Secret Management│ Azure Key Vault via Secrets Store CSI Driver     │
│ Micro-segmentation       │ Cilium / Calico eBPF NetworkPolicies             │
└──────────────────────────┴──────────────────────────────────────────────────┘
```

### 7.1 Security Group Configuration Matrix

```text
[ AWS ALB SG ] ──(443)──> [ EKS Worker Node SG ] ──(443/IPsec)──> [ Azure AKS SG ] ──(5432)──> [ Postgres SG ]
```

#### AWS EKS Node Security Group (`sg-eks-nodes`)
* **Ingress:** Allow `TCP 443` from ALB Subnet (`10.100.70.0/24`).
* **Egress:** Allow `TCP 443` to Azure AKS Ingress Subnet (`10.200.68.0/24`).
* **Egress:** Allow `UDP 500` & `UDP 4500` to Azure VPN Gateway for IPsec IKE negotiations.

#### Azure AKS Security Group (`nsg-aks-nodes`)
* **Ingress:** Allow `TCP 443` strictly from AWS EKS Pod Subnets (`10.100.0.0/19`, `10.100.32.0/19`).
* **Egress:** Allow `TCP 5432` to Azure PostgreSQL Subnet (`10.200.70.0/28`).

#### Azure PostgreSQL Private Link Security Group (`nsg-postgres-db`)
* **Ingress:** Allow `TCP 5432` strictly from Azure AKS Subnet (`10.200.64.0/24`).
* **Egress:** Deny All (`0.0.0.0/0`).

### 7.2 Micro-segmentation via Kubernetes NetworkPolicy

#### AWS EKS Egress NetworkPolicy (`frontend-egress-policy.yaml`)
```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-aks-backend-egress
  namespace: production
spec:
  podSelector:
    matchLabels:
      app: frontend-service
  policyTypes:
  - Egress
  egress:
  - to:
    - ipBlock:
        cidr: 10.200.68.0/24
    ports:
    - protocol: TCP
      port: 443
```

#### Azure AKS Ingress/Egress NetworkPolicy (`backend-isolation-policy.yaml`)
```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: isolate-backend-api
  namespace: production
spec:
  podSelector:
    matchLabels:
      app: backend-api
  policyTypes:
  - Ingress
  - Egress
  ingress:
  - from:
    - ipBlock:
        cidr: 10.100.0.0/19
    - ipBlock:
        cidr: 10.100.32.0/19
    ports:
    - protocol: TCP
      port: 443
  egress:
  - to:
    - ipBlock:
        cidr: 10.200.70.0/28
    ports:
    - protocol: TCP
      port: 5432
```

---

## 8. High Availability, Disaster Recovery & Operational Runbooks

### 8.1 Redundancy Standards
* **Multi-Zone Pod & Node Distribution:** EKS and AKS node groups are deployed across 3 Availability Zones with `topologySpreadConstraints` configured to maintain high availability during single-zone outages.
* **Dual IPsec Tunnel Failover:** AWS Transit Gateway provisions dual active-active IPsec tunnels. BGP path metrics automatically reroute traffic within sub-second thresholds if a single tunnel degrades.

### 8.2 Operational Telemetry & Monitoring Metrics
* **Network Metrics:** Monitor `TunnelDataIn`, `TunnelDataOut`, and `BGPPeerStatus` in AWS CloudWatch; track `TunnelBandwidth` and `IPsecErrors` in Azure Monitor.
* **Alerting SLA Thresholds:** Trigger Severity 1 alerts if BGP session state drops below `Established` or TCP packet retransmissions exceed `2.5%` over 5 minutes.