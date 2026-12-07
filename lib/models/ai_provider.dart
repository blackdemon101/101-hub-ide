import 'dart:convert';

enum ApiFormat { openaiCompatible, gemini, anthropic }

class AIProvider {
  final String id;
  final String name;
  final ApiFormat format;
  final String baseUrl;
  final String apiKey;
  final String model;
  final Map<String, String> customHeaders;
  final double temperature;
  final int maxTokens;

  const AIProvider({
    required this.id,
    required this.name,
    required this.format,
    required this.baseUrl,
    required this.apiKey,
    required this.model,
    this.customHeaders = const {},
    this.temperature = 0.2,
    this.maxTokens = 8192,
  });

  static ApiFormat detectFormatFromUrl(String url) {
    final lower = url.toLowerCase();
    if (lower.contains('generativelanguage.googleapis.com')) {
      return ApiFormat.gemini;
    }
    if (lower.contains('anthropic.com')) {
      return ApiFormat.anthropic;
    }
    return ApiFormat.openaiCompatible;
  }

  AIProvider copyWith({
    String? id,
    String? name,
    ApiFormat? format,
    String? baseUrl,
    String? apiKey,
    String? model,
    Map<String, String>? customHeaders,
    double? temperature,
    int? maxTokens,
  }) {
    return AIProvider(
      id: id ?? this.id,
      name: name ?? this.name,
      format: format ?? this.format,
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
      customHeaders: customHeaders ?? this.customHeaders,
      temperature: temperature ?? this.temperature,
      maxTokens: maxTokens ?? this.maxTokens,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'format': format.name,
        'baseUrl': baseUrl,
        'apiKey': apiKey,
        'model': model,
        'customHeaders': customHeaders,
        'temperature': temperature,
        'maxTokens': maxTokens,
      };

  factory AIProvider.fromJson(Map<String, dynamic> json) {
    return AIProvider(
      id: json['id'] as String? ?? DateTime.now().millisecondsSinceEpoch.toString(),
      name: json['name'] as String? ?? 'Custom Provider',
      format: ApiFormat.values.firstWhere(
        (e) => e.name == json['format'],
        orElse: () => ApiFormat.openaiCompatible,
      ),
      baseUrl: json['baseUrl'] as String? ?? '',
      apiKey: json['apiKey'] as String? ?? '',
      model: json['model'] as String? ?? '',
      customHeaders: (json['customHeaders'] as Map<String, dynamic>?)
              ?.map((k, v) => MapEntry(k, v.toString())) ??
          {},
      temperature: (json['temperature'] as num?)?.toDouble() ?? 0.2,
      maxTokens: (json['maxTokens'] as num?)?.toInt() ?? 8192,
    );
  }

  static String encodeList(List<AIProvider> list) =>
      jsonEncode(list.map((e) => e.toJson()).toList());

  static List<AIProvider> decodeList(String raw) {
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .map((e) => AIProvider.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static List<AIProvider> presets() => const [
        AIProvider(
          id: 'preset_openai',
          name: 'OpenAI',
          format: ApiFormat.openaiCompatible,
          baseUrl: 'https://api.openai.com/v1',
          apiKey: '',
          model: 'gpt-4o',
        ),
        AIProvider(
          id: 'preset_gemini',
          name: 'Google Gemini',
          format: ApiFormat.gemini,
          baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
          apiKey: '',
          model: 'gemini-2.5-flash',
        ),
        AIProvider(
          id: 'preset_anthropic',
          name: 'Anthropic Claude',
          format: ApiFormat.anthropic,
          baseUrl: 'https://api.anthropic.com/v1',
          apiKey: '',
          model: 'claude-sonnet-4-20250514',
        ),
        AIProvider(
          id: 'preset_openrouter',
          name: 'OpenRouter',
          format: ApiFormat.openaiCompatible,
          baseUrl: 'https://openrouter.ai/api/v1',
          apiKey: '',
          model: 'anthropic/claude-3.5-sonnet',
        ),
        AIProvider(
          id: 'preset_deepseek',
          name: 'DeepSeek',
          format: ApiFormat.openaiCompatible,
          baseUrl: 'https://api.deepseek.com/v1',
          apiKey: '',
          model: 'deepseek-chat',
        ),
        AIProvider(
          id: 'preset_groq',
          name: 'Groq',
          format: ApiFormat.openaiCompatible,
          baseUrl: 'https://api.groq.com/openai/v1',
          apiKey: '',
          model: 'llama-3.3-70b-versatile',
        ),
        AIProvider(
          id: 'preset_xai',
          name: 'xAI Grok',
          format: ApiFormat.openaiCompatible,
          baseUrl: 'https://api.x.ai/v1',
          apiKey: '',
          model: 'grok-2-latest',
        ),
        AIProvider(
          id: 'preset_mistral',
          name: 'Mistral AI',
          format: ApiFormat.openaiCompatible,
          baseUrl: 'https://api.mistral.ai/v1',
          apiKey: '',
          model: 'codestral-latest',
        ),
        AIProvider(
          id: 'preset_together',
          name: 'Together AI',
          format: ApiFormat.openaiCompatible,
          baseUrl: 'https://api.together.xyz/v1',
          apiKey: '',
          model: 'Qwen/Qwen2.5-Coder-32B-Instruct',
        ),
        AIProvider(
          id: 'preset_cerebras',
          name: 'Cerebras',
          format: ApiFormat.openaiCompatible,
          baseUrl: 'https://api.cerebras.ai/v1',
          apiKey: '',
          model: 'llama-3.3-70b',
        ),
        AIProvider(
          id: 'preset_fireworks',
          name: 'Fireworks AI',
          format: ApiFormat.openaiCompatible,
          baseUrl: 'https://api.fireworks.ai/inference/v1',
          apiKey: '',
          model: 'accounts/fireworks/models/deepseek-v3',
        ),
        AIProvider(
          id: 'preset_ollama',
          name: 'Ollama (محلي)',
          format: ApiFormat.openaiCompatible,
          baseUrl: 'http://127.0.0.1:11434/v1',
          apiKey: 'ollama',
          model: 'qwen2.5-coder:7b',
        ),
        AIProvider(
          id: 'preset_lmstudio',
          name: 'LM Studio (محلي)',
          format: ApiFormat.openaiCompatible,
          baseUrl: 'http://127.0.0.1:1234/v1',
          apiKey: 'lm-studio',
          model: 'local-model',
        ),
      ];
}
