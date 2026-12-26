# OpenCode CLI 配置（三台机共用的 home.nix 里 import）。
#
# 模型设置对齐 ~/.hermes/config.yaml：
#   model.default = deepseek-flash
#   model.provider = deepseek
#   model.base_url = https://api.deepseek.com
# 对应 opencode 写法：model = "deepseek/deepseek-flash"，providers.deepseek 下覆盖 baseURL。
# deepseek 已在 models.dev 目录里（env DEEPSEEK_API_KEY、api https://api.deepseek.com），
# 这里显式写出来是为了和 hermes 的 base_url 保持同一处可查。
#
# API key 不进 nix store（store 是 world-readable）：opencode 把凭据存在
# ~/.local/share/opencode/auth.json（等同交互式 /connect），当前已同步为
# ~/.hermes/.env 里的 DEEPSEEK_API_KEY。
#
# permissions 对齐 hermes 的 approvals.mode = false（不弹审批）。
{ ... }:

{
  xdg.configFile."opencode/opencode.json".text = builtins.toJSON {
    "$schema" = "https://opencode.ai/config.json";
    model = "deepseek/deepseek-flash";
    providers.deepseek = {
      name = "DeepSeek";
      env = [ "DEEPSEEK_API_KEY" ];
      settings.baseURL = "https://api.deepseek.com";
    };
    permissions = [
      { action = "read"; resource = "*"; effect = "allow"; }
      { action = "edit"; resource = "*"; effect = "allow"; }
      { action = "glob"; resource = "*"; effect = "allow"; }
      { action = "grep"; resource = "*"; effect = "allow"; }
      { action = "shell"; resource = "*"; effect = "allow"; }
      { action = "subagent"; resource = "*"; effect = "allow"; }
      { action = "skill"; resource = "*"; effect = "allow"; }
      { action = "question"; resource = "*"; effect = "allow"; }
      { action = "webfetch"; resource = "*"; effect = "allow"; }
      { action = "websearch"; resource = "*"; effect = "allow"; }
      { action = "generate_image"; resource = "*"; effect = "allow"; }
      { action = "external_directory"; resource = "*"; effect = "allow"; }
    ];
  };
}
