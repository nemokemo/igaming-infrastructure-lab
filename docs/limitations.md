# Design decisions and limitations

- The namespace is IaC; the cluster is ephemeral kind, **not** a managed cloud network. A production design would require VPC/IAM, multi-AZ nodes, ingress/TLS and identity.
- Two replicas protect against one pod replacement but do not protect against a single-node outage. PDB is for voluntary disruptions, not crashes or scaling to zero.
- App stores no data. Real sessions would need durable storage, backups, RPO/RTO and restore tests. No fabricated DB recovery result.
- Prometheus uses local ephemeral storage; production needs longer retention and authenticated access. Grafana anonymous viewer is only suitable for a private isolated demo.
- The lab exposes no public endpoint and uses synthetic data; external alert routing, secrets management and production access controls are not demonstrated.
- k6 generates bounded load only against the lab. p95 and errors in one short sample do not establish an SLA.
- Locally loaded image is convenient for offline kind; real CI would publish an immutable signed image to a registry, then commit the digest to environment configuration.
- GitOps automatically synchronizes current main branch; production should pin revisions and require promotion/review gates.
- AI-assisted implementation is not equivalent to commercial DevOps employment; candidates should reproduce and explain each failure scenario independently.
