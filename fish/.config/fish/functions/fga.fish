function fga --description 'Fuzzy-pick a changed file and git add it'
    set -l selected (git diff --name-only | fzf --border bold --preview 'bat --color=always --line-range :50 {}')
    or return
    git add $selected
end
