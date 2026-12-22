using Microsoft.EntityFrameworkCore;

var builder = WebApplication.CreateBuilder(args);
builder.Services.AddOpenApi();
builder.Services.AddDbContext<Board>(options =>
    options.UseSqlite("Data Source=" + (Environment.GetEnvironmentVariable("DB_PATH") ?? "board.db")));
var app = builder.Build();
using (var scope = app.Services.CreateScope())
    scope.ServiceProvider.GetRequiredService<Board>().Database.EnsureCreated();

app.MapOpenApi();
app.MapGet("/health/live", () => Results.Ok());
app.MapGet("/health/ready", async (Board db) =>
    await db.Database.CanConnectAsync() ? Results.Ok() : Results.StatusCode(503));
app.MapGet("/api/incidents", (Board db) => db.Incidents.AsNoTracking()
    .OrderByDescending(i => i.Id).Take(100).ToListAsync());
app.MapPost("/api/incidents", async Task<IResult> (Input input, Board db) =>
{
    var title = input.Title?.Trim();
    if (string.IsNullOrEmpty(title) || title.Length > 120 || input.Severity is not ("P1" or "P2" or "P3"))
        return Results.BadRequest();
    var item = new Incident { Title = title, Severity = input.Severity };
    db.Incidents.Add(item);
    await db.SaveChangesAsync();
    return Results.Created($"/api/incidents/{item.Id}", item);
});
app.MapPut("/api/incidents/{id:int}/resolve", async Task<IResult> (int id, Board db) =>
{
    var item = await db.Incidents.FindAsync(id);
    if (item is null) return Results.NotFound();
    item.Resolved = true;
    await db.SaveChangesAsync();
    return Results.Ok(item);
});
app.Run();

record Input(string? Title, string? Severity);
class Board(DbContextOptions<Board> options) : DbContext(options)
{
    public DbSet<Incident> Incidents => Set<Incident>();
}
class Incident
{
    public int Id { get; set; }
    public required string Title { get; set; }
    public required string Severity { get; set; }
    public bool Resolved { get; set; }
    public DateTime CreatedUtc { get; set; } = DateTime.UtcNow;
}
