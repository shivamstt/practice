#!/usr/bin/env bash
#
# preflight-vpce-egress.sh
#
# Pre-flight check for the 292-rule sgOutToIntVpce plan in
# migration-iac/terraform/environments/prod/core/1.
#
# It verifies, for each of the 73 workload security groups, that:
#   1) Adding 4 more egress rules will NOT exceed the AWS per-SG rule limit
#      (default 60). Anything close to the limit shows as WARN/OVER.
#   2) None of the 4 rules ALREADY exists in AWS — which would otherwise
#      cause `terraform apply` to fail with InvalidPermission.Duplicate.
#
# Usage:
#   cd ~/Repositories/migration-iac/terraform/environments/prod/core/1
#   bash ~/Repositories/practice/preflight-vpce-egress.sh
#
# Requirements: terraform, aws CLI, jq. AWS creds with ec2:DescribeSecurityGroups.
#

set -uo pipefail

# --- The 4 target VPCE security group IDs (from the plan) ---
TARGET_SGS=(
  sg-01835d4bd637127e7
  sg-034b68b960f3bca1d
  sg-0b2176db2a7e9d60b
  sg-0e3c587eee6b076dd
)

# --- The 73 workload module names (from the plan) ---
MODULES=(
  AlienVault01 AlienVault02 Nessus01 SFTP TCGAWSDC01
  access-key admin-aggregate adprovisioner alteryxdb bcgw bows businessunit
  clbnas03 client client-aggregate collateral consumer consumer-aggregate
  consumer-security customerservice-aggregate datasync db_SiteCoreMSSQL01
  db_cms01 db_prod01 db_prod02 db_prod03 db_prod04 dbbastionWin01 delivery
  denied-delivery di_billing di_reporting eventcollector global-au-mysql1-db
  global-au-mysql2-db global-au-mysql3-db global-au-mysql4-db inventory kali
  lbapi lgwcron location loungegateway loungekey-portal loungepass loungepass-cms
  lpcron lsb-processor partner-aggregate payment payment-card payment-network
  ppbo ppbo-reports ppbocron price pricelesscities product rule security sift
  singleusepass sitecorecd sitecorecm sitecoresolr00nix sitecoresolr01nix
  squidproxy subscription te_sql_arc_pro1 te_sql_preprod te_sql_rep_pro2
  te_sql_wit_pro01 workflow
)

LIMIT=60      # AWS default rules-per-SG-per-direction
WARN_AT=50    # warn when current egress count is above this

# --- Colors (only when stdout is a TTY) ---
if [[ -t 1 ]]; then
  RED=$'\033[0;31m'; YELLOW=$'\033[0;33m'; GREEN=$'\033[0;32m'
  BOLD=$'\033[1m';   DIM=$'\033[2m';        NC=$'\033[0m'
else
  RED=''; YELLOW=''; GREEN=''; BOLD=''; DIM=''; NC=''
fi

# --- Tooling check ---
for cmd in terraform aws jq; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "${RED}error:${NC} $cmd not found in PATH"; exit 1; }
done

# ============================================================================
# Step 1: pull state once
# ============================================================================
echo "${BOLD}[1/3]${NC} Pulling Terraform state..."
STATE_JSON=$(terraform state pull 2>/dev/null) || {
  echo "${RED}error:${NC} 'terraform state pull' failed. Are you in the core/1 directory?"
  exit 1
}

# ============================================================================
# Step 2: resolve module name -> workload SG ID from state
# ============================================================================
echo "${BOLD}[2/3]${NC} Resolving workload SG IDs..."
declare -A MOD_TO_SG=()
MISSING_MODULES=()
SG_LIST=()

for mod in "${MODULES[@]}"; do
  sg=$(echo "$STATE_JSON" | jq -r --arg m "module.$mod" '
    .resources[]?
    | select(.module == $m and .type == "aws_security_group" and .name == "secGroup")
    | .instances[0].attributes.id // empty')
  if [[ -z "$sg" ]]; then
    MISSING_MODULES+=("$mod")
    MOD_TO_SG[$mod]=""
  else
    MOD_TO_SG[$mod]="$sg"
    SG_LIST+=("$sg")
  fi
done
echo "       ${#SG_LIST[@]} / ${#MODULES[@]} workload SGs found in state"
if (( ${#MISSING_MODULES[@]} > 0 )); then
  echo "       ${YELLOW}not in state:${NC} ${MISSING_MODULES[*]}"
fi

# ============================================================================
# Step 3: one AWS call to get egress rules for all workload SGs
# ============================================================================
echo "${BOLD}[3/3]${NC} Querying AWS (one batch DescribeSecurityGroups)..."
SG_DATA=$(aws ec2 describe-security-groups --group-ids "${SG_LIST[@]}" \
  --query 'SecurityGroups[].{id: GroupId, egress: IpPermissionsEgress}' \
  --output json 2>/dev/null) || {
  echo "${RED}error:${NC} AWS DescribeSecurityGroups failed. Check credentials/region."
  exit 1
}

declare -A EGRESS_COUNT=()
declare -A EGRESS_TARGETS=()
while IFS=$'\t' read -r sg_id egress_count targets; do
  EGRESS_COUNT[$sg_id]=$egress_count
  EGRESS_TARGETS[$sg_id]="$targets"
done < <(echo "$SG_DATA" | jq -r '.[] |
  [
    .id,
    (.egress | length),
    ([.egress[].UserIdGroupPairs[]?.GroupId] | unique | join(" "))
  ] | @tsv')

# ============================================================================
# Report
# ============================================================================
echo ""
echo "${BOLD}== Pre-flight report ==${NC}"
printf "%-30s  %-22s  %7s  %-6s  %s\n" "MODULE" "SG_ID" "EGRESS" "QUOTA" "DUPLICATES"
printf "%-30s  %-22s  %7s  %-6s  %s\n" "------" "-----" "------" "-----" "----------"

RED_HITS=0; YELLOW_HITS=0; GREEN_HITS=0; SKIPPED=0

for mod in "${MODULES[@]}"; do
  sg=${MOD_TO_SG[$mod]}

  if [[ -z "$sg" ]]; then
    printf "%-30s  ${DIM}%-22s${NC}  %7s  %-6s  %s\n" "$mod" "(not in state)" "-" "-" "-"
    ((SKIPPED++))
    continue
  fi

  count=${EGRESS_COUNT[$sg]:-?}
  targets=${EGRESS_TARGETS[$sg]:-}

  # Quota check (we're going to add 4)
  if [[ "$count" == "?" ]]; then
    quota_word="${RED}ERR${NC} "
    ((RED_HITS++))
  elif (( count + 4 > LIMIT )); then
    quota_word="${RED}OVER${NC}"
    ((RED_HITS++))
  elif (( count > WARN_AT )); then
    quota_word="${YELLOW}WARN${NC}"
    ((YELLOW_HITS++))
  else
    quota_word="${GREEN}OK${NC}  "
  fi

  # Duplicate check (any of the 4 target SGs already referenced?)
  dup_count=0
  for tsg in "${TARGET_SGS[@]}"; do
    [[ " $targets " == *" $tsg "* ]] && ((dup_count++))
  done

  if (( dup_count > 0 )); then
    dup_word="${RED}${dup_count}/4 EXIST${NC}"
    ((RED_HITS++))
  else
    dup_word="${GREEN}NONE${NC}"
  fi

  # Bump green only if both checks were green
  if [[ "$quota_word" == *OK* && "$dup_word" == *NONE* ]]; then
    ((GREEN_HITS++))
  fi

  printf "%-30s  %-22s  %7s  %b  %b\n" "$mod" "$sg" "$count" "$quota_word" "$dup_word"
done

# ============================================================================
# Verdict
# ============================================================================
echo ""
echo "${BOLD}== Verdict ==${NC}"
echo "  ${GREEN}green${NC}: $GREEN_HITS    ${YELLOW}warn${NC}: $YELLOW_HITS    ${RED}red${NC}: $RED_HITS    ${DIM}skipped${NC}: $SKIPPED"
echo ""

if (( RED_HITS == 0 && YELLOW_HITS == 0 && SKIPPED == 0 )); then
  echo "${GREEN}${BOLD}SAFE TO APPLY${NC} — all 73 workload SGs have headroom and no duplicate rules."
  exit 0
elif (( RED_HITS == 0 )); then
  echo "${YELLOW}${BOLD}APPLY OK, BUT TIGHT${NC} — $YELLOW_HITS SG(s) are within $((LIMIT - WARN_AT)) of the rule limit."
  echo "Consider requesting a quota increase before any further expansion."
  exit 0
else
  echo "${RED}${BOLD}DO NOT APPLY YET${NC} — $RED_HITS issue(s) need attention:"
  echo "  - SGs marked ${RED}OVER${NC}: AWS will reject with RulesPerSecurityGroupLimitExceeded."
  echo "    Fix: request a quota increase, or remove unused egress rules first."
  echo "  - SGs marked ${RED}N/4 EXIST${NC}: those rules already exist in AWS."
  echo "    Fix: 'terraform import' for each existing rule, or skip in code."
  exit 1
fi
