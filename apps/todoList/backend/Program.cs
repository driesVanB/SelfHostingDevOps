using MySqlConnector;
using TodoList.Api.Models;


if (string.Equals(
    Environment.GetEnvironmentVariable("ASPNETCORE_ENVIRONMENT"),
    "Development",
    StringComparison.OrdinalIgnoreCase))
{
    DotNetEnv.Env.TraversePath().Load();
}

var builder = WebApplication.CreateBuilder(args);


var connectionStringBuilder = new MySqlConnectionStringBuilder
{
    Server = builder.Configuration["MYSQL_HOST"] ?? "127.0.0.1",
    Port = uint.TryParse(builder.Configuration["MYSQL_PORT"], out var port)
        ? port
        : 3307,

    Database = builder.Configuration["MYSQL_DATABASE"]
        ?? throw new InvalidOperationException("MYSQL_DATABASE is missing."),

    UserID = builder.Configuration["MYSQL_USER"]
        ?? throw new InvalidOperationException("MYSQL_USER is missing."),

    Password = builder.Configuration["MYSQL_PASSWORD"]
        ?? throw new InvalidOperationException("MYSQL_PASSWORD is missing.")
};

var connectionString = connectionStringBuilder.ConnectionString;

var app = builder.Build();


app.MapGet("/", () => "Todo List API");


app.MapGet("/api/health", () =>
{
    return Results.Ok(new
    {
        status = "ok",
        message = "Todo API is running"
    });
});


app.MapGet("/api/health/database", async (ILogger<Program> logger) =>
{
    try
    {
        await using var connection = new MySqlConnection(connectionString);

        await connection.OpenAsync();

        await using var command = new MySqlCommand("SELECT 1;", connection);

        var result = await command.ExecuteScalarAsync();

        return Results.Ok(new
        {
            status = "ok",
            database = "connected",
            queryResult = result
        });
    }
    catch (Exception exception)
    {
        logger.LogError(exception, "Database connection test failed.");

        return Results.Problem(
            "Database connection failed. Check application logs."
        );
    }
});



app.MapGet("/api/todos", async () =>
{
    await using var connection = new MySqlConnection(connectionString);

    await connection.OpenAsync();

    const string sql = """
        SELECT id, title, is_completed, created_at
        FROM todos
        ORDER BY created_at DESC, id DESC;
        """;

    await using var command = new MySqlCommand(sql, connection);

    await using var reader = await command.ExecuteReaderAsync();

    var todos = new List<TodoItem>();

    while (await reader.ReadAsync())
    {
        todos.Add(new TodoItem
        {
            Id = reader.GetInt32(0),
            Title = reader.GetString(1),
            IsCompleted = reader.GetBoolean(2),
            CreatedAt = reader.GetDateTime(3)
        });
    }

    return Results.Ok(todos);
});




app.MapPost("/api/todos", async (CreateTodoRequest request) =>
{

    var title = request.Title?.Trim();

    if (string.IsNullOrWhiteSpace(title))
    {
        return Results.BadRequest(new
        {
            message = "Title is required."
        });
    }

    if (title.Length > 200)
    {
        return Results.BadRequest(new
        {
            message = "Title cannot be longer than 200 characters."
        });
    }

    await using var connection = new MySqlConnection(connectionString);

    await connection.OpenAsync();

    // Voeg de taak toe aan de database
    const string insertSql = """
        INSERT INTO todos (title)
        VALUES (@title);
        """;

    await using var insertCommand = new MySqlCommand(insertSql, connection);

    insertCommand.Parameters.AddWithValue("@title", title);

    await insertCommand.ExecuteNonQueryAsync();


    const string selectSql = """
        SELECT id, title, is_completed, created_at
        FROM todos
        WHERE id = LAST_INSERT_ID();
        """;

    await using var selectCommand = new MySqlCommand(selectSql, connection);

    await using var reader = await selectCommand.ExecuteReaderAsync();

    await reader.ReadAsync();

    var todo = new TodoItem
    {
        Id = reader.GetInt32(0),
        Title = reader.GetString(1),
        IsCompleted = reader.GetBoolean(2),
        CreatedAt = reader.GetDateTime(3)
    };

    return Results.Created($"/api/todos/{todo.Id}", todo);
});



app.MapPut("/api/todos/{id:int}", async (int id, UpdateTodoRequest request) =>
{
    if (id <= 0)
    {
        return Results.BadRequest(new
        {
            message = "Invalid todo ID."
        });
    }

    await using var connection = new MySqlConnection(connectionString);

    await connection.OpenAsync();


    const string updateSql = """
        UPDATE todos
        SET is_completed = @isCompleted
        WHERE id = @id;
        """;

    await using var updateCommand = new MySqlCommand(updateSql, connection);

    updateCommand.Parameters.AddWithValue("@isCompleted", request.IsCompleted);
    updateCommand.Parameters.AddWithValue("@id", id);

    await updateCommand.ExecuteNonQueryAsync();


    const string selectSql = """
        SELECT id, title, is_completed, created_at
        FROM todos
        WHERE id = @id;
        """;

    await using var selectCommand = new MySqlCommand(selectSql, connection);

    selectCommand.Parameters.AddWithValue("@id", id);

    await using var reader = await selectCommand.ExecuteReaderAsync();

    if (!await reader.ReadAsync())
    {
        return Results.NotFound(new
        {
            message = "Todo not found."
        });
    }

    var todo = new TodoItem
    {
        Id = reader.GetInt32(0),
        Title = reader.GetString(1),
        IsCompleted = reader.GetBoolean(2),
        CreatedAt = reader.GetDateTime(3)
    };

    return Results.Ok(todo);
});



app.MapDelete("/api/todos/{id:int}", async (int id) =>
{
    if (id <= 0)
    {
        return Results.BadRequest(new
        {
            message = "Invalid todo ID."
        });
    }

    await using var connection = new MySqlConnection(connectionString);

    await connection.OpenAsync();

    const string sql = """
        DELETE FROM todos
        WHERE id = @id;
        """;

    await using var command = new MySqlCommand(sql, connection);

    command.Parameters.AddWithValue("@id", id);

    var affectedRows = await command.ExecuteNonQueryAsync();

    if (affectedRows == 0)
    {
        return Results.NotFound(new
        {
            message = "Todo not found."
        });
    }

    return Results.NoContent();
});


app.Run();