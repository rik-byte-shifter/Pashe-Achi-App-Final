/// Outcome of an AI call. The UI falls back silently except for [rateLimited].
sealed class AiResult<T> {
  const AiResult();
}

class AiSuccess<T> extends AiResult<T> {
  const AiSuccess(this.value);
  final T value;
}

class AiDisabled<T> extends AiResult<T> {
  const AiDisabled();
}

class AiOffline<T> extends AiResult<T> {
  const AiOffline();
}

class AiRateLimited<T> extends AiResult<T> {
  const AiRateLimited();
}

class AiFailure<T> extends AiResult<T> {
  const AiFailure(this.code);
  final String code;
}
