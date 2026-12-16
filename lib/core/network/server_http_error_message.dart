/// Converts server and CDN HTTP failures into short user-facing messages.
///
/// Callers retain the status code on their exception for compatibility and
/// diagnostics, but should show this message instead of a raw HTTP code.
String serverHttpErrorMessage(int statusCode) => switch (statusCode) {
  200 => '服务器不支持此请求',
  400 => '请求格式有误，请检查服务器地址和参数',
  401 => '登录已失效，请重新登录',
  403 => '无访问权限，请联系服主确认账号或 IP 限制',
  404 => '资源不存在，请检查地址或刷新缓存',
  405 => '请求方式不受支持，请检查客户端或代理配置',
  500 => '服务器内部错误，请稍后重试',
  501 => '服务器暂不支持此功能',
  502 || 503 || 504 => '网关或上游服务暂时不可用，请稍后重试',
  505 => '服务器不支持当前 HTTP 版本',
  520 => '源站响应异常，请稍后重试',
  521 => '源站拒绝连接，请联系服主',
  522 || 524 => '源站连接或响应超时，请稍后重试',
  523 => '无法访问源站，请检查源站地址和网络',
  525 || 526 => '源站 HTTPS 握手或证书异常，请联系服主',
  530 => 'CDN 无法访问源站，请联系服主检查域名解析',
  _ => '服务器请求失败，请稍后重试',
};
