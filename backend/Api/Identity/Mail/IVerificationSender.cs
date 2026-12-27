namespace AutoCompass.Identity.Mail;

public interface IVerificationSender
{
    Task SendAsync(string email, string token, CancellationToken cancellationToken);
}
