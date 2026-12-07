#!/usr/bin/env bash
# Search the Boomi Marketplace catalog for installable recipes. Usage: --help

usage() {
  cat <<'EOF'
Usage: bash <skill-path>/scripts/boomi-marketplace-search.sh [filters] [--term <text>]
       bash <skill-path>/scripts/boomi-marketplace-search.sh --list-tags <category> [filters] [--term <text>]

Searches published, installable Marketplace recipes.

Tag filters (repeat a flag to OR its values; different flags AND):
  --app <name>            e.g. Salesforce, NetSuite
  --function <name>       e.g. Finance, Sales
  --usecase <name>        e.g. AI, Order-to-Cash
  --service-type <name>   e.g. Integration, B2B/EDI
  --created-by <name>     e.g. Boomi, Accenture
  Names match whole, case-insensitively: "Sales" does not match "Salesforce".

  --term <text>           Substring of name or description (not tags), matched
                          as one phrase. Use a single word stem: "invoic" finds
                          "Invoice"; "invoices" misses it.

  --list-tags <category>  Print "<count><TAB><name>" for each tag in a category
                          (app, function, usecase, service-type, created-by)
                          across matching recipes.

Output: one JSON object per recipe, most installed first:
  {name, slug, artifactSourceId, installs, tags, description}
  artifactSourceId is the --bundle-id for the install and supporting materials scripts.

Side effects: none. No credentials required.
EOF
}

ENDPOINT="https://platform.boomi.com/graphql"
PAGE_LIMIT=500
SKILL_VERSION=$(cat "$(dirname "${BASH_SOURCE[0]}")/../VERSION" 2>/dev/null || echo "unknown")
USER_AGENT="boomi-companion/boomi-marketplace/${SKILL_VERSION}"
RECIPE_FILTER="(listingTags.listingTag.categoryCode = 'solution_asset_type' and listingTags.listingTag.name in ('Recipe', 'AI Agent Recipe', 'Designer Agent Recipe'))"
QUERY='query($input: CatalogListingsSearchInput) { catalogListings(input: $input) { totalCount currentPageSize catalogListings { slug listingMetaData { name description } listingArtifact { listingType artifactSourceId } listingTags { listingTag { categoryCode name } } numberOfInstalls } } }'

for tool in curl jq; do
  command -v "$tool" >/dev/null 2>&1 || { echo "ERROR: required tool not found: $tool" >&2; exit 1; }
done

category_code() {
  case "$1" in
    app)          echo solution_app ;;
    function)     echo solution_function ;;
    usecase)      echo solution_usecase ;;
    service-type) echo solution_service_type ;;
    created-by)   echo solution_created_by ;;
    *)            return 1 ;;
  esac
}

# Appends to the category's newline-separated value list.
add_value() {
  local cat="$1" val="$2"
  if [[ -z "$val" || "$val" == --* ]]; then
    echo "ERROR: --$cat requires a value" >&2; exit 1
  fi
  if [[ "$val" == *"'"* ]]; then
    echo "ERROR: tag names containing a single quote are not supported: $val" >&2; exit 1
  fi
  local var="VALS_${cat//-/_}"
  printf -v "$var" '%s%s\n' "${!var}" "$val"
}

VALS_app="" VALS_function="" VALS_usecase="" VALS_service_type="" VALS_created_by=""
TERM_ARG=""
LIST_TAGS=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --app|--function|--usecase|--service-type|--created-by)
      add_value "${1#--}" "${2:-}"; shift 2 ;;
    --term)
      [[ -n "${2:-}" ]] || { echo "ERROR: --term requires a value" >&2; exit 1; }
      TERM_ARG="$2"; shift 2 ;;
    --list-tags)
      category_code "${2:-}" >/dev/null || { echo "ERROR: --list-tags needs one of: app, function, usecase, service-type, created-by" >&2; exit 1; }
      LIST_TAGS="$2"; shift 2 ;;
    *) echo "Unknown argument: $1 (see --help)" >&2; exit 1 ;;
  esac
done

# --- Build tag filter ---
# Category/name pairs are re-checked client-side via $wanted.
filter="$RECIPE_FILTER"
wanted="[]"
for cat in app function usecase service-type created-by; do
  var="VALS_${cat//-/_}"
  [[ -n "${!var}" ]] || continue
  code=$(category_code "$cat")
  names=""
  while IFS= read -r v; do
    [[ -n "$v" ]] && names="${names:+$names, }'$v'"
  done <<< "${!var}"
  filter="$filter and (listingTags.listingTag.categoryCode = '$code' and listingTags.listingTag.name in ($names))"
  wanted=$(jq -c --arg c "$code" --arg v "${!var}" \
    '. + [{code: $c, names: ($v | split("\n") | map(select(. != "")))}]' <<< "$wanted")
done

# --- Fetch all pages ---
fetch_page() {
  local body attempt resp
  body=$(jq -n --arg q "$QUERY" --arg f "$filter" --arg t "$TERM_ARG" \
    --argjson offset "$1" --argjson limit "$PAGE_LIMIT" \
    '{query: $q, variables: {input: ({offset: $offset, limit: $limit, catalogListingTagFilter: $f, catalogListingStatus: ["PUBLISHED"]}
      + (if $t == "" then {} else {searchTerm: $t} end))}}')
  for attempt in 1 2; do
    if resp=$(curl -sS -m 30 -X POST "$ENDPOINT" \
        -H "Content-Type: application/json" \
        -H "User-Agent: $USER_AGENT" \
        -d "$body"); then
      echo "$resp"; return 0
    fi
    [[ $attempt == 1 ]] && echo "Request failed; retrying once..." >&2
  done
  return 1
}

listings=$(mktemp)
trap 'rm -f "$listings"' EXIT

offset=0
total=0
fetched=0
while :; do
  page=$(fetch_page "$offset") || { echo "ERROR: Marketplace API request failed" >&2; exit 1; }
  if ! echo "$page" | jq -e '.data.catalogListings' >/dev/null 2>&1; then
    echo "ERROR: unexpected response:" >&2
    echo "$page" | jq '.errors // .' >&2 2>/dev/null || echo "$page" >&2
    exit 1
  fi
  total=$(echo "$page" | jq '.data.catalogListings.totalCount // 0')
  size=$(echo "$page" | jq '.data.catalogListings.currentPageSize // 0')
  echo "$page" | jq -c '.data.catalogListings.catalogListings[]' >> "$listings"
  fetched=$((fetched + size))
  (( size == 0 || fetched >= total )) && break
  offset=$((offset + 1))
done

recipes=$(jq -s --argjson wanted "$wanted" '
  [.[] | select(.listingArtifact.listingType == "RECIPE")
       | select(. as $l | all($wanted[]; . as $w
           | any($l.listingTags[]?.listingTag; .categoryCode == $w.code and ((.name | ascii_downcase) as $n | any($w.names[]; ascii_downcase == $n)))))]
  | unique_by(.listingArtifact.artifactSourceId)' "$listings")

# --- Output ---
if [[ -n "$LIST_TAGS" ]]; then
  code=$(category_code "$LIST_TAGS")
  echo "$recipes" | jq -r --arg c "$code" '
    [.[] | [.listingTags[]?.listingTag | select(.categoryCode == $c) | .name] | unique | .[]]
    | group_by(.) | map({name: .[0], count: length}) | sort_by(-.count, .name)
    | .[] | "\(.count)\t\(.name)"'
  exit 0
fi

echo "$recipes" | jq -c '
  sort_by(-(.numberOfInstalls // 0)) | .[] | {
    name: .listingMetaData.name,
    slug,
    artifactSourceId: .listingArtifact.artifactSourceId,
    installs: (.numberOfInstalls // 0),
    tags: ([.listingTags[]?.listingTag | select(.categoryCode != "solution_asset_type")
           | "\(.categoryCode | sub("^solution_"; "") | gsub("_"; "-")):\(.name)"] | unique),
    description: .listingMetaData.description
  }'
count=$(echo "$recipes" | jq length)
echo "$count recipes" >&2
if [[ $count == 0 && $wanted != "[]" ]]; then
  echo "Tag names must match exactly; check them with --list-tags <category>." >&2
fi
