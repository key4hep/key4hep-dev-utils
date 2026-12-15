#!/usr/bin/env bash
# This script checks the commits after the last tag in all the repositories and
# prints the commit messages for those commits

# It can be used before making a release to make sure all the commits in the
# repositories belong in a tag

# list of repos to exclude
exclude_key4hep=("key4hep-doc" "key4hep-dev-utils" "key4hep-spack" "key4hep-tutorials" "key4hep-images" "documents" "k4LCIOReader" "key4hep-actions" "dmx" "key4hep-reco-validation" "Gaudi" "spack" "key4DCMTSim" "key4hep-validation" "FCCDetectors" "DD4hep" "key4hep-web" "k4GeneratorsConfig-doc" "k4Bench" "key4hep-julia-fwk" ".github" "k4Opt" "key4hep.github.io" "TrackerPerformanceScripts" "k4Pandora" "k4OptHub")
exclude_ilcsoft=("ILDPerformance" "ILDConfig" "Phoenix-ILD" "ILCDelphes" "MarlinMT" "MarlinRecoMT" "obsolete_MemoryMonitor" "SiDPerformance" "ilcsoftDoc" "ilcsoft.github.io" "obsolete_FastJetClustering")
exclude_aidasoft=("management" "aidasoft.github.io" "DDParsers" "run-lcg-view")
exclude_hepfcc=("spack" "jenkins-pipelines" "fcc-spi" "glossary" "WebTools" "fcc-tutorials" "hep-fcc.github.io" "fcc-spack" "root2gltf" "LiveSoftwareTutorials" "FCCeePhysicsStudies" "fcc-cvmfs" "EventProducer" "bib-studies" "fccsw-meetings" "fcc-physics-events" "fcc-sw-web" "FCCSW" "ALLEGRO" "FCCAnalysesWeb" "FCCDIRAC" "FCChhPhysicsPerformance" "k4DTF" "FCCTests" "dual-readout" "FCC-Publications" "umb-bookstore-example" "umb-template" "fcc-physics-events-old" "ral" "fcc-drs" "mc-productions-tutorials" "FlatTreeAnalyzer" "HoughTransform" "ressources" "gitbook-plugin-panels" "fcc_datasets" "gitbook-plugin-katex-auto-render" "AuxTools" "IDEADetectorSIM" "MDI" "k4TrickTrackSeeding" "fcc-edm-legacy" "papas" "fcc-physics" "tkLayout")
exclude=()
for name in "${exclude_key4hep[@]}"; do
    exclude+=("key4hep/$name")
done
for name in "${exclude_ilcsoft[@]}"; do
    exclude+=("iLCSoft/$name")
done
for name in "${exclude_aidasoft[@]}"; do
    exclude+=("AIDASoft/$name")
done
for name in "${exclude_hepfcc[@]}"; do
    exclude+=("HEP-FCC/$name")
done
repositories=("PandoraPFAOrg/LCContent" "lcfiplus/LCFIPlus" "delphes/delphes")
orgs=(key4hep iLCSoft AIDASoft HEP-FCC)
tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT

for org in "${orgs[@]}"; do
    gh repo list "$org" --limit 1000 --json=nameWithOwner --jq='.[] | .nameWithOwner' > "$tmpdir/org-$org" &
done
wait
for org in "${orgs[@]}"; do
    repositories+=($(cat "$tmpdir/org-$org"))
done

declare -A excluded
for ex in "${exclude[@]}"; do
    excluded[$ex]=1
done
filtered=()
for repo in "${repositories[@]}"; do
    [ -z "${excluded[$repo]}" ] && filtered+=("$repo")
done

check_repo() {
    local repo=$1
    # Get the latest published release tag, including prereleases
    last_tag=$(gh api repos/"$repo"/releases --jq '[.[] | select(.draft == false)][0].tag_name // empty' 2>/dev/null)
    if [ -z "$last_tag" ] || echo "$last_tag" | grep -q "Not Found"; then
        last_tag=$(gh api repos/"$repo"/tags --jq '.[0].name // empty' 2>/dev/null)
    fi
    if [ -z "$last_tag" ]; then
        echo "No tag found in $repo"
        echo "-------------------------------------------------------------"
        return
    fi
    date=$(gh api repos/$repo/commits/$last_tag --jq '.commit.author.date' | tr -d '"' )

    text=$(gh api "repos/$repo/commits" --jq '.[] | select(.commit.author.date > "'"$date"'" ) | (.sha[0:7] + " " + (.commit.message | split("\n")[0]))')
    if [ -n "$text" ]; then
        echo "Commits in $repo after the tag $last_tag:"
        echo "$text"
        echo "-------------------------------------------------------------"
    fi
}
export -f check_repo
export tmpdir

# Run the checks in parallel, writing each result to its own file so the
# output keeps the original order
for i in "${!filtered[@]}"; do
    printf '%s %s\n' "$i" "${filtered[$i]}"
done | xargs -P "${JOBS:-16}" -n 2 bash -c 'check_repo "$2" > "$tmpdir/$1.tmp"; mv "$tmpdir/$1.tmp" "$tmpdir/$1"' _ &

for i in "${!filtered[@]}"; do
    # Wait until the result for this repo is ready, files are renamed when complete
    while [ ! -e "$tmpdir/$i" ]; do sleep 0.2; done
    cat "$tmpdir/$i"
done
wait
