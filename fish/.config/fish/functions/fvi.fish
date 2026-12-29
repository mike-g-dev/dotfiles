function fvi --description 'Fuzzy-pick a file and open it in nvim'
    set -l selected (fzf --border bold --preview 'bat --color=always --line-range :50 {}')
    or return
    nvim $selected
end
