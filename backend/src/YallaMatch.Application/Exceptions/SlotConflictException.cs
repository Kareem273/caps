namespace YallaMatch.Application.Exceptions;

public sealed class SlotConflictException(string message) : Exception(message);
