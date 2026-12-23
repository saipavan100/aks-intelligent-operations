# Compile with the SDK in a disposable build stage.
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY Incidents.csproj Program.cs ./
RUN dotnet publish -c Release -o /out
# Ship only the runtime and published output.
FROM mcr.microsoft.com/dotnet/aspnet:10.0
WORKDIR /app
COPY --from=build /out .
# Use container-local storage for sample data.
ENV DB_PATH=/tmp/board.db ASPNETCORE_HTTP_PORTS=8080
# Drop root privileges.
USER $APP_UID
ENTRYPOINT ["dotnet","Incidents.dll"]
