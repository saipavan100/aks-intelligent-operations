using Microsoft.EntityFrameworkCore;

// Configure the HTTP host before accepting requests.
var builder = WebApplication.CreateBuilder(args);
builder.Services.AddOpenApi();
// Use one database context per request.
builder.Services.AddDbContext<Board>(options =>
    options.UseSqlite("Data Source=" + (Environment.GetEnvironmentVariable("DB_PATH") ?? "board.db")));
var app = builder.Build();
// Initialize the demo database within a short-lived scope.
using (var scope = app.Services.CreateScope())
    scope.ServiceProvider.GetRequiredService<Board>().Database.EnsureCreated();

app.MapOpenApi();
// The liveness check tests the process.
app.MapGet("/health/live", () => Results.Ok());
// Readiness also checks the database.
app.MapGet("/health/ready", async (Board db) =>
    await db.Database.CanConnectAsync() ? Results.Ok() : Results.StatusCode(503));
// Bound the list returned to the dashboard.
app.MapGet("/api/incidents", (Board db) => db.Incidents.AsNoTracking()
    .OrderByDescending(i => i.Id).Take(100).ToListAsync());
// Validate the request before saving an incident.
app.MapPost("/api/incidents", async Task<IResult> (Input input, Board db) =>
{
    var title = input.Title?.Trim();
    if (string.IsNullOrEmpty(title) || title.Length > 120 || input.Severity is not ("P1" or "P2" or "P3"))
        return Results.BadRequest();
    var item = new Incident { Title = title, Severity = input.Severity };
    db.Incidents.Add(item);
    // Commit the insert before returning its ID.
    await db.SaveChangesAsync();
    return Results.Created($"/api/incidents/{item.Id}", item);
});
// Change only the incident identified by the route.
app.MapPut("/api/incidents/{id:int}/resolve", async Task<IResult> (int id, Board db) =>
{
    var item = await db.Incidents.FindAsync(id);
    if (item is null) return Results.NotFound();
    item.Resolved = true;
    await db.SaveChangesAsync();
    return Results.Ok(item);
});
app.Run();

// Separate the input contract from the stored entity.
record Input(string? Title, string? Severity);
// Map the incidents collection to SQLite.
class Board(DbContextOptions<Board> options) : DbContext(options)
{
    public DbSet<Incident> Incidents => Set<Incident>();
}
// This entity represents one persisted row.
class Incident
{
    public int Id { get; set; }
    public required string Title { get; set; }
    public required string Severity { get; set; }
    public bool Resolved { get; set; }
    public DateTime CreatedUtc { get; set; } = DateTime.UtcNow;
}
