alias Alem.Repo
alias Alem.Accounts

# Clean existing data
Repo.delete_all(Alem.Schemas.Document)
Repo.delete_all(Alem.Accounts.User)
Repo.delete_all(Alem.Accounts.Tenant)

IO.puts("🌱 Seeding database with BOTH individual and organization tenants...\n")

# ============================================================================
# INDIVIDUAL TENANTS (Personal Accounts)
# ============================================================================

IO.puts("📦 Creating Individual Tenants...")

{:ok, {tenant_alice, user_alice}} = Accounts.create_tenant(%{
  name: "Alice Personal",
  type: "individual",
  owner_email: "alice@example.com",
  owner_password: "password123",
  owner_name: "Alice Johnson",
  storage_limit_gb: 10
})

IO.puts("  ✅ Individual: Alice Johnson")
IO.puts("     Email: #{user_alice.email}")
IO.puts("     Tenant ID: #{tenant_alice.id}")
IO.puts("     Type: #{tenant_alice.type}\n")

{:ok, {tenant_bob, user_bob}} = Accounts.create_tenant(%{
  name: "Bob Personal",
  type: "individual",
  owner_email: "bob@example.com",
  owner_password: "password123",
  owner_name: "Bob Smith",
  storage_limit_gb: 10
})

IO.puts("  ✅ Individual: Bob Smith")
IO.puts("     Email: #{user_bob.email}")
IO.puts("     Tenant ID: #{tenant_bob.id}")
IO.puts("     Type: #{tenant_bob.type}\n")

# ============================================================================
# ORGANIZATION TENANTS (Companies)
# ============================================================================

IO.puts("🏢 Creating Organization Tenant...")

{:ok, org_tenant} = Accounts.create_tenant(%{
  name: "Acme Corporation",
  type: "organization",
  status: "active",
  storage_limit_gb: 100,
  settings: %{
    "industry" => "Technology",
    "size" => "50-100 employees"
  }
})

IO.puts("  ✅ Organization: Acme Corporation")
IO.puts("     Tenant ID: #{org_tenant.id}")
IO.puts("     Type: #{org_tenant.type}")
IO.puts("     Storage Limit: #{org_tenant.storage_limit_gb}GB\n")

# Add multiple users to organization
{:ok, user_charlie} = Accounts.create_user(%{
  tenant_id: org_tenant.id,
  email: "charlie@acme.com",
  password: "password123",
  full_name: "Charlie Admin",
  role: "owner",
  status: "active"
})

IO.puts("  👤 Added User: Charlie Admin (Owner)")
IO.puts("     Email: #{user_charlie.email}")
IO.puts("     Role: #{user_charlie.role}")
IO.puts("     Tenant ID: #{user_charlie.tenant_id}\n")

{:ok, user_diana} = Accounts.create_user(%{
  tenant_id: org_tenant.id,
  email: "diana@acme.com",
  password: "password123",
  full_name: "Diana Member",
  role: "admin",
  status: "active"
})

IO.puts("  👤 Added User: Diana Member (Admin)")
IO.puts("     Email: #{user_diana.email}")
IO.puts("     Role: #{user_diana.role}")
IO.puts("     Tenant ID: #{user_diana.tenant_id}\n")

{:ok, user_eve} = Accounts.create_user(%{
  tenant_id: org_tenant.id,
  email: "eve@acme.com",
  password: "password123",
  full_name: "Eve Regular",
  role: "member",
  status: "active"
})

IO.puts("  👤 Added User: Eve Regular (Member)")
IO.puts("     Email: #{user_eve.email}")
IO.puts("     Role: #{user_eve.role}")
IO.puts("     Tenant ID: #{user_eve.tenant_id}\n")

# ============================================================================
# Generate Tokens
# ============================================================================

{:ok, token_alice} = Accounts.generate_token(user_alice)
{:ok, token_bob} = Accounts.generate_token(user_bob)
{:ok, token_charlie} = Accounts.generate_token(user_charlie)
{:ok, token_diana} = Accounts.generate_token(user_diana)
{:ok, token_eve} = Accounts.generate_token(user_eve)

IO.puts("""

🎉 Seeding Complete!

═══════════════════════════════════════════════════════════════════
                     INDIVIDUAL ACCOUNTS
═══════════════════════════════════════════════════════════════════

1️⃣  Alice Johnson (Individual)
   📧 Email:     alice@example.com
   🔑 Password:  password123
   🆔 Tenant ID: #{tenant_alice.id}
   📦 Type:      #{tenant_alice.type}
   🔐 Token:     #{String.slice(token_alice, 0, 50)}...

   💾 Storage Path: s3://perkeep/cas/#{tenant_alice.id}/
   🗄️  CouchDB:     alem_#{tenant_alice.id}_#{String.slice(user_alice.id, 0, 7)}

───────────────────────────────────────────────────────────────────

2️⃣  Bob Smith (Individual)
   📧 Email:     bob@example.com
   🔑 Password:  password123
   🆔 Tenant ID: #{tenant_bob.id}
   📦 Type:      #{tenant_bob.type}
   🔐 Token:     #{String.slice(token_bob, 0, 50)}...

   💾 Storage Path: s3://perkeep/cas/#{tenant_bob.id}/
   🗄️  CouchDB:     alem_#{tenant_bob.id}_#{String.slice(user_bob.id, 0, 7)}

═══════════════════════════════════════════════════════════════════
                    ORGANIZATION ACCOUNT
═══════════════════════════════════════════════════════════════════

🏢 Acme Corporation
   🆔 Tenant ID:      #{org_tenant.id}
   📦 Type:           #{org_tenant.type}
   💾 Storage Limit:  #{org_tenant.storage_limit_gb}GB
   👥 Members:        3 users

   💾 Storage Path: s3://perkeep/cas/#{org_tenant.id}/

   Team Members:
   ─────────────────────────────────────────────────────────────

   3️⃣  Charlie Admin (Owner)
      📧 Email:     charlie@acme.com
      🔑 Password:  password123
      👔 Role:      owner
      🆔 Tenant ID: #{org_tenant.id} ← SAME as organization
      🔐 Token:     #{String.slice(token_charlie, 0, 50)}...

   4️⃣  Diana Member (Admin)
      📧 Email:     diana@acme.com
      🔑 Password:  password123
      👔 Role:      admin
      🆔 Tenant ID: #{org_tenant.id} ← SAME as organization
      🔐 Token:     #{String.slice(token_diana, 0, 50)}...

   5️⃣  Eve Regular (Member)
      📧 Email:     eve@acme.com
      🔑 Password:  password123
      👔 Role:      member
      🆔 Tenant ID: #{org_tenant.id} ← SAME as organization
      🔐 Token:     #{String.slice(token_eve, 0, 50)}...

═══════════════════════════════════════════════════════════════════
                        KEY DIFFERENCES
═══════════════════════════════════════════════════════════════════

INDIVIDUAL TENANT (Alice):
  • 1 tenant_id = 1 user (Alice only)
  • Documents are private to Alice
  • Storage isolated to Alice's tenant

ORGANIZATION TENANT (Acme Corp):
  • 1 tenant_id = Multiple users (Charlie, Diana, Eve)
  • Documents shared across ALL members
  • Storage shared across organization
  • Role-based permissions (owner > admin > member)

═══════════════════════════════════════════════════════════════════
                      🧪 TEST COMMANDS
═══════════════════════════════════════════════════════════════════

# Test 1: Alice uploads (individual)
curl -X POST http://localhost:4000/api/upload \\
  -H "Authorization: Bearer #{token_alice}" \\
  -F "file=@test.txt"

# Test 2: Charlie uploads (organization owner)
curl -X POST http://localhost:4000/api/upload \\
  -H "Authorization: Bearer #{token_charlie}" \\
  -F "file=@company-doc.pdf"

# Test 3: Diana lists documents (sees Charlie's upload!)
curl http://localhost:4000/api/documents \\
  -H "Authorization: Bearer #{token_diana}"

# Test 4: Eve also sees the same documents
curl http://localhost:4000/api/documents \\
  -H "Authorization: Bearer #{token_eve}"

═══════════════════════════════════════════════════════════════════
""")
