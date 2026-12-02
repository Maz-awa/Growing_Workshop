<#
.SYNOPSIS
    一键 add + commit + push 当前分支。

.DESCRIPTION
    不带参数时自动生成 "wip: 时间" 的提交信息。
    建议用 pwsh 运行；如果你想双击，用同目录的 push.cmd。

.EXAMPLE
    .\push.ps1
    .\push.ps1 "修好了拼接检测"

.NOTES
    - 会把当前所有改动（含新文件）都暂存，介意的话先自己 git add。
    - 凭据过期时这里推不上去，需要在终端手动跑一次 git push 重新登录。
#>

[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Message = ""
)

$env:GIT_TERMINAL_PROMPT = '0'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

# ---- 0. 确认在仓库里 ----
git rev-parse --is-inside-work-tree *> $null
if ($LASTEXITCODE -ne 0) {
    Write-Host '[x] 当前目录不是 git 仓库' -ForegroundColor Red
    exit 1
}

# ---- 1. 暂存 ----
git add -A
if ($LASTEXITCODE -ne 0) {
    Write-Host '[x] git add 失败' -ForegroundColor Red
    exit 1
}

# ---- 2. 有改动就提交 ----
$staged = @(git diff --cached --name-only | Where-Object { $_ -ne '' })

if ($staged.Count -gt 0) {
    if ([string]::IsNullOrWhiteSpace($Message)) {
        $Message = 'wip: ' + (Get-Date -Format 'yyyy-MM-dd HH:mm')
    }

    Write-Host "[*] 提交 $($staged.Count) 个文件" -ForegroundColor Cyan
    $staged | ForEach-Object { Write-Host "      $_" -ForegroundColor DarkGray }

    git commit -m $Message
    if ($LASTEXITCODE -ne 0) {
        Write-Host '[x] 提交失败（检查 user.name / user.email 是否配置）' -ForegroundColor Red
        exit 1
    }
}
else {
    Write-Host '[*] 没有新改动，直接推送' -ForegroundColor Yellow
}

# ---- 3. 推当前分支 ----
$branch = git rev-parse --abbrev-ref HEAD

git rev-parse --abbrev-ref --symbolic-full-name '@{u}' *> $null
if ($LASTEXITCODE -eq 0) {
    Write-Host "[*] 推送到 origin/$branch ..." -ForegroundColor Cyan
    git push 2>&1 | ForEach-Object { Write-Host $_ }
}
else {
    Write-Host "[*] 首次推送，建立跟踪 origin/$branch ..." -ForegroundColor Cyan
    git push -u origin $branch 2>&1 | ForEach-Object { Write-Host $_ }
}

if ($LASTEXITCODE -eq 0) {
    Write-Host '[ok] 完成' -ForegroundColor Green
}
else {
    Write-Host '[x] 推送失败：凭据可能过期，请在终端手动跑一次 git push 重新登录。' -ForegroundColor Red
    exit 1
}
