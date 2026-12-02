
USE master;
GO
IF DB_ID(N'BlogConservacionMarina') IS NOT NULL
BEGIN
    ALTER DATABASE BlogConservacionMarina SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE BlogConservacionMarina;
END
GO
CREATE DATABASE BlogConservacionMarina COLLATE Modern_Spanish_CI_AS;
GO
ALTER DATABASE BlogConservacionMarina SET RECOVERY FULL;
GO
USE BlogConservacionMarina;
GO

/*
   2. TABLAS Y RESTRICCIONES (corresponden a la Figura 11 del informe)
 */
CREATE TABLE dbo.tblUsuario (
    ID_Usuario               INT IDENTITY(1,1) NOT NULL,
    Alias                    NVARCHAR(30)  NOT NULL,
    Correo                   NVARCHAR(254) NOT NULL,
    Hash_Contrasena          VARCHAR(255)  NOT NULL,          -- hash Argon2id, nunca la contraseña
    Rol                      VARCHAR(15)   NOT NULL,
    Activo                   BIT           NOT NULL CONSTRAINT DF_Usuario_Activo DEFAULT (1),
    Creado_En                DATETIME2(3)  NOT NULL CONSTRAINT DF_Usuario_Creado DEFAULT (SYSUTCDATETIME()),
    Aceptacion_Privacidad_En DATETIME2(3)  NOT NULL,
    CONSTRAINT PK_tblUsuario PRIMARY KEY CLUSTERED (ID_Usuario),
    CONSTRAINT UQ_Usuario_Alias  UNIQUE (Alias),
    CONSTRAINT UQ_Usuario_Correo UNIQUE (Correo),
    CONSTRAINT CK_Usuario_Rol CHECK (Rol IN ('ESTUDIANTE', 'ADMINISTRADOR'))
);

CREATE TABLE dbo.tblSesion (
    ID_Sesion        BIGINT IDENTITY(1,1) NOT NULL,
    ID_Usuario       INT          NOT NULL,
    Token_Hash       BINARY(32)   NOT NULL,                   -- SHA-256 del token de la cookie
    Creada_En        DATETIME2(3) NOT NULL CONSTRAINT DF_Sesion_Creada DEFAULT (SYSUTCDATETIME()),
    Ultimo_Acceso_En DATETIME2(3) NOT NULL CONSTRAINT DF_Sesion_Acceso DEFAULT (SYSUTCDATETIME()),
    Cerrada_En       DATETIME2(3) NULL,
    CONSTRAINT PK_tblSesion PRIMARY KEY CLUSTERED (ID_Sesion),
    CONSTRAINT UQ_Sesion_Token UNIQUE (Token_Hash),
    CONSTRAINT FK_Sesion_Usuario FOREIGN KEY (ID_Usuario) REFERENCES dbo.tblUsuario (ID_Usuario)
);

CREATE TABLE dbo.tblCategoria (
    ID_Categoria INT IDENTITY(1,1) NOT NULL,
    Nombre       NVARCHAR(100) NOT NULL,
    CONSTRAINT PK_tblCategoria PRIMARY KEY CLUSTERED (ID_Categoria),
    CONSTRAINT UQ_Categoria_Nombre UNIQUE (Nombre)
);

CREATE TABLE dbo.tblPublicacion (
    ID_Publicacion    INT IDENTITY(1,1) NOT NULL,
    ID_Categoria      INT           NOT NULL,
    ID_Usuario        INT           NOT NULL,                 -- autor responsable
    Titulo            NVARCHAR(200) NOT NULL,
    Cuerpo            NVARCHAR(MAX) NOT NULL,
    Estado            VARCHAR(10)   NOT NULL CONSTRAINT DF_Publicacion_Estado DEFAULT ('BORRADOR'),
    Creada_En         DATETIME2(3)  NOT NULL CONSTRAINT DF_Publicacion_Creada DEFAULT (SYSUTCDATETIME()),
    Fecha_Publicacion DATETIME2(3)  NULL,
    CONSTRAINT PK_tblPublicacion PRIMARY KEY CLUSTERED (ID_Publicacion),
    CONSTRAINT FK_Publicacion_Categoria FOREIGN KEY (ID_Categoria) REFERENCES dbo.tblCategoria (ID_Categoria),
    CONSTRAINT FK_Publicacion_Usuario   FOREIGN KEY (ID_Usuario)   REFERENCES dbo.tblUsuario (ID_Usuario),
    CONSTRAINT CK_Publicacion_Estado CHECK (Estado IN ('BORRADOR', 'PUBLICADA', 'ARCHIVADA')),
    CONSTRAINT CK_Publicacion_Fecha  CHECK (Estado = 'BORRADOR' OR Fecha_Publicacion IS NOT NULL)
);

CREATE TABLE dbo.tblFuente (
    ID_Fuente      INT IDENTITY(1,1) NOT NULL,
    ID_Publicacion INT           NOT NULL,
    Autor          NVARCHAR(200) NOT NULL,
    Titulo         NVARCHAR(250) NOT NULL,
    URL            NVARCHAR(500) NOT NULL,
    Fecha_Consulta DATE          NOT NULL,
    CONSTRAINT PK_tblFuente PRIMARY KEY CLUSTERED (ID_Fuente),
    CONSTRAINT FK_Fuente_Publicacion FOREIGN KEY (ID_Publicacion) REFERENCES dbo.tblPublicacion (ID_Publicacion),
    CONSTRAINT CK_Fuente_URL CHECK (URL LIKE 'https://%' OR URL LIKE 'http://%')
);

CREATE TABLE dbo.tblQuiz (
    ID_Quiz        INT IDENTITY(1,1) NOT NULL,
    ID_Publicacion INT           NOT NULL,
    Titulo         NVARCHAR(150) NOT NULL,
    Estado         VARCHAR(10)   NOT NULL CONSTRAINT DF_Quiz_Estado DEFAULT ('BORRADOR'),
    Congelado_En   DATETIME2(3)  NULL,                        -- se llena con el primer intento (RD08)
    CONSTRAINT PK_tblQuiz PRIMARY KEY CLUSTERED (ID_Quiz),
    CONSTRAINT UQ_Quiz_Publicacion UNIQUE (ID_Publicacion),   -- cero o un quiz por publicación (RD02)
    CONSTRAINT FK_Quiz_Publicacion FOREIGN KEY (ID_Publicacion) REFERENCES dbo.tblPublicacion (ID_Publicacion),
    CONSTRAINT CK_Quiz_Estado CHECK (Estado IN ('BORRADOR', 'PUBLICADO', 'ARCHIVADO'))
);

CREATE TABLE dbo.tblPregunta (
    ID_Pregunta INT IDENTITY(1,1) NOT NULL,
    ID_Quiz     INT            NOT NULL,
    Enunciado   NVARCHAR(500)  NOT NULL,
    Explicacion NVARCHAR(1000) NOT NULL,
    Orden       TINYINT        NOT NULL,
    CONSTRAINT PK_tblPregunta PRIMARY KEY CLUSTERED (ID_Pregunta),
    CONSTRAINT UQ_Pregunta_Orden UNIQUE (ID_Quiz, Orden),
    CONSTRAINT FK_Pregunta_Quiz FOREIGN KEY (ID_Quiz) REFERENCES dbo.tblQuiz (ID_Quiz)
);

CREATE TABLE dbo.tblOpcion (
    ID_Opcion   INT IDENTITY(1,1) NOT NULL,
    ID_Pregunta INT           NOT NULL,
    Texto       NVARCHAR(300) NOT NULL,
    Correcto    BIT           NOT NULL CONSTRAINT DF_Opcion_Correcto DEFAULT (0),
    Orden       TINYINT       NOT NULL,
    CONSTRAINT PK_tblOpcion PRIMARY KEY CLUSTERED (ID_Opcion),
    CONSTRAINT UQ_Opcion_Pregunta UNIQUE (ID_Pregunta, ID_Opcion),  -- permite la FK compuesta de tblRespuesta
    CONSTRAINT UQ_Opcion_Orden UNIQUE (ID_Pregunta, Orden),
    CONSTRAINT FK_Opcion_Pregunta FOREIGN KEY (ID_Pregunta) REFERENCES dbo.tblPregunta (ID_Pregunta),
    CONSTRAINT CK_Opcion_Orden CHECK (Orden BETWEEN 1 AND 6)
);

CREATE TABLE dbo.tblIntento (
    ID_Intento  INT IDENTITY(1,1) NOT NULL,
    ID_Quiz     INT          NOT NULL,
    ID_Usuario  INT          NOT NULL,
    Estado      VARCHAR(10)  NOT NULL CONSTRAINT DF_Intento_Estado DEFAULT ('EN_CURSO'),
    Iniciado_En DATETIME2(3) NOT NULL CONSTRAINT DF_Intento_Iniciado DEFAULT (SYSUTCDATETIME()),
    Recibida_En DATETIME2(3) NULL,                            -- desempate del ranking (RD07)
    Total       TINYINT      NOT NULL,                        -- preguntas del quiz al iniciar
    Aciertos    TINYINT      NULL,
    Puntaje     DECIMAL(5,2) NULL,
    CONSTRAINT PK_tblIntento PRIMARY KEY CLUSTERED (ID_Intento),
    CONSTRAINT UQ_Intento_UsuarioQuiz UNIQUE (ID_Usuario, ID_Quiz),   -- un intento por quiz (RD05)
    CONSTRAINT FK_Intento_Quiz    FOREIGN KEY (ID_Quiz)    REFERENCES dbo.tblQuiz (ID_Quiz),
    CONSTRAINT FK_Intento_Usuario FOREIGN KEY (ID_Usuario) REFERENCES dbo.tblUsuario (ID_Usuario),
    CONSTRAINT CK_Intento_Estado  CHECK (Estado IN ('EN_CURSO', 'ENVIADO')),
    CONSTRAINT CK_Intento_Puntaje CHECK (Puntaje BETWEEN 0 AND 100),
    -- coherencia de los datos guardados: total mayor que cero, aciertos <= total
    -- y puntaje igual a redondear(100 * aciertos / total, 2) (RD06)
    CONSTRAINT CK_Intento_Coherencia CHECK (
        Total > 0 AND (
            (Estado = 'EN_CURSO' AND Aciertos IS NULL AND Puntaje IS NULL AND Recibida_En IS NULL)
         OR (Estado = 'ENVIADO'  AND Aciertos IS NOT NULL AND Aciertos <= Total
             AND Recibida_En IS NOT NULL
             AND Puntaje = CAST(ROUND(100.0 * Aciertos / Total, 2) AS DECIMAL(5,2)))
        ))
);

CREATE TABLE dbo.tblRespuesta (
    ID_Intento  INT NOT NULL,
    ID_Pregunta INT NOT NULL,
    ID_Opcion   INT NOT NULL,
    CONSTRAINT PK_tblRespuesta PRIMARY KEY CLUSTERED (ID_Intento, ID_Pregunta),
    CONSTRAINT FK_Respuesta_Intento  FOREIGN KEY (ID_Intento)  REFERENCES dbo.tblIntento (ID_Intento),
    CONSTRAINT FK_Respuesta_Pregunta FOREIGN KEY (ID_Pregunta) REFERENCES dbo.tblPregunta (ID_Pregunta),
    -- la opción elegida debe pertenecer a la misma pregunta
    CONSTRAINT FK_Respuesta_Opcion FOREIGN KEY (ID_Pregunta, ID_Opcion)
        REFERENCES dbo.tblOpcion (ID_Pregunta, ID_Opcion)
    -- que la pregunta sea del quiz del intento lo validan sp_GuardarRespuesta y sp_EnviarIntento
);

CREATE TABLE dbo.tblRegistroAdministrativo (
    ID_Registro BIGINT IDENTITY(1,1) NOT NULL,
    ID_Usuario  INT           NOT NULL,
    Accion      VARCHAR(12)   NOT NULL,
    Entidad     VARCHAR(20)   NOT NULL,
    ID_Entidad  INT           NOT NULL,
    Fecha       DATETIME2(3)  NOT NULL CONSTRAINT DF_Registro_Fecha DEFAULT (SYSUTCDATETIME()),
    Detalle     NVARCHAR(400) NULL,
    -- la PK es NONCLUSTERED porque el índice agrupado de esta tabla es por fecha
    CONSTRAINT PK_tblRegistroAdministrativo PRIMARY KEY NONCLUSTERED (ID_Registro),
    CONSTRAINT FK_Registro_Usuario FOREIGN KEY (ID_Usuario) REFERENCES dbo.tblUsuario (ID_Usuario),
    CONSTRAINT CK_Registro_Accion CHECK (Accion IN ('CREACION', 'MODIFICACION', 'PUBLICACION', 'ARCHIVO', 'ELIMINACION')),
    CONSTRAINT CK_Registro_Entidad CHECK (Entidad IN ('CATEGORIA', 'PUBLICACION', 'FUENTE', 'QUIZ', 'PREGUNTA', 'OPCION'))
);
GO

/*    3. ÍNDICES */
-- único índice agrupado de tblRegistroAdministrativo: consultas por rango de fechas (RF18)
CREATE CLUSTERED INDEX CIX_Registro_Fecha
    ON dbo.tblRegistroAdministrativo (Fecha, ID_Registro);

-- listado público por categoría sin leer el cuerpo (RF01)
CREATE NONCLUSTERED INDEX IX_Publicacion_Estado_Categoria
    ON dbo.tblPublicacion (Estado, ID_Categoria, Fecha_Publicacion DESC)
    INCLUDE (Titulo);

-- ranking ya ordenado según RD07 (RF17)
CREATE NONCLUSTERED INDEX IX_Intento_Ranking
    ON dbo.tblIntento (ID_Quiz, Puntaje DESC, Recibida_En ASC, ID_Intento ASC)
    INCLUDE (ID_Usuario)
    WHERE Estado = 'ENVIADO';

-- como máximo una opción correcta por pregunta (RD03); que exista al menos una
-- lo exige sp_PublicarQuiz
CREATE UNIQUE NONCLUSTERED INDEX UX_Opcion_UnaCorrecta
    ON dbo.tblOpcion (ID_Pregunta)
    WHERE Correcto = 1;

-- fuentes de una publicación (RF02)
CREATE NONCLUSTERED INDEX IX_Fuente_Publicacion
    ON dbo.tblFuente (ID_Publicacion);
GO

/*    4. VISTAS*/
CREATE VIEW dbo.vw_PublicacionesPublicadas AS
SELECT p.ID_Publicacion, p.Titulo, p.Fecha_Publicacion,
       c.ID_Categoria, c.Nombre AS Categoria,
       u.Alias AS Autor,
       q.ID_Quiz
FROM dbo.tblPublicacion p
JOIN dbo.tblCategoria c ON c.ID_Categoria = p.ID_Categoria
JOIN dbo.tblUsuario  u ON u.ID_Usuario   = p.ID_Usuario
LEFT JOIN dbo.tblQuiz q ON q.ID_Publicacion = p.ID_Publicacion AND q.Estado = 'PUBLICADO'
WHERE p.Estado = 'PUBLICADA';
GO

CREATE VIEW dbo.vw_RankingQuiz AS
SELECT i.ID_Quiz,
       ROW_NUMBER() OVER (PARTITION BY i.ID_Quiz
                          ORDER BY i.Puntaje DESC, i.Recibida_En ASC, i.ID_Intento ASC) AS Posicion,
       u.Alias,                      -- solo alias: sin correo ni respuestas (RD11)
       i.Puntaje,
       i.Recibida_En
FROM dbo.tblIntento i
JOIN dbo.tblUsuario u ON u.ID_Usuario = i.ID_Usuario
WHERE i.Estado = 'ENVIADO';
GO

/* 5. PROCEDIMIENTOS ALMACENADOS */

-- RF14: crea el intento o devuelve el existente; congela el quiz con el primer intento
CREATE PROCEDURE dbo.sp_IniciarOReanudarIntento
    @ID_Usuario INT,
    @ID_Quiz    INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @ID_Intento INT, @Total TINYINT;

    IF NOT EXISTS (SELECT 1 FROM dbo.tblUsuario
                   WHERE ID_Usuario = @ID_Usuario AND Rol = 'ESTUDIANTE' AND Activo = 1)
        THROW 50001, N'Solo un estudiante activo puede iniciar un intento puntuable.', 1;

    BEGIN TRANSACTION;
        -- UPDLOCK + HOLDLOCK: si llegan dos solicitudes a la vez, la segunda espera
        SELECT @ID_Intento = ID_Intento
        FROM dbo.tblIntento WITH (UPDLOCK, HOLDLOCK)
        WHERE ID_Usuario = @ID_Usuario AND ID_Quiz = @ID_Quiz;

        IF @ID_Intento IS NULL
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM dbo.tblQuiz q
                           JOIN dbo.tblPublicacion p ON p.ID_Publicacion = q.ID_Publicacion
                           WHERE q.ID_Quiz = @ID_Quiz AND q.Estado = 'PUBLICADO' AND p.Estado = 'PUBLICADA')
                THROW 50002, N'Este quiz no admite nuevos intentos.', 1;

            SELECT @Total = COUNT(*) FROM dbo.tblPregunta WHERE ID_Quiz = @ID_Quiz;

            UPDATE dbo.tblQuiz SET Congelado_En = SYSUTCDATETIME()
            WHERE ID_Quiz = @ID_Quiz AND Congelado_En IS NULL;          -- RD08

            INSERT INTO dbo.tblIntento (ID_Quiz, ID_Usuario, Total)
            VALUES (@ID_Quiz, @ID_Usuario, @Total);
            SET @ID_Intento = SCOPE_IDENTITY();
        END
    COMMIT TRANSACTION;

    -- datos del intento y respuestas ya guardadas (para reanudar en cualquier dispositivo)
    SELECT ID_Intento, ID_Quiz, Estado, Total, Aciertos, Puntaje, Recibida_En
    FROM dbo.tblIntento WHERE ID_Intento = @ID_Intento;
    SELECT ID_Pregunta, ID_Opcion FROM dbo.tblRespuesta WHERE ID_Intento = @ID_Intento;
END
GO

-- RF14: guarda (o cambia) la respuesta de una pregunta mientras el intento está EN_CURSO
CREATE PROCEDURE dbo.sp_GuardarRespuesta
    @ID_Intento  INT,
    @ID_Usuario  INT,
    @ID_Pregunta INT,
    @ID_Opcion   INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @ID_Quiz INT, @Estado VARCHAR(10), @Titular INT;

    BEGIN TRANSACTION;
        SELECT @ID_Quiz = ID_Quiz, @Estado = Estado, @Titular = ID_Usuario
        FROM dbo.tblIntento WITH (UPDLOCK, ROWLOCK)
        WHERE ID_Intento = @ID_Intento;

        IF @ID_Quiz IS NULL OR @Titular <> @ID_Usuario
            THROW 50003, N'El intento no existe o no pertenece al usuario.', 1;
        IF @Estado <> 'EN_CURSO'
            THROW 50004, N'El intento ya fue enviado y no admite cambios.', 1;
        -- la pregunta debe ser del quiz del intento (RF15)
        IF NOT EXISTS (SELECT 1 FROM dbo.tblPregunta
                       WHERE ID_Pregunta = @ID_Pregunta AND ID_Quiz = @ID_Quiz)
            THROW 50005, N'La pregunta no pertenece al quiz del intento.', 1;

        UPDATE dbo.tblRespuesta SET ID_Opcion = @ID_Opcion
        WHERE ID_Intento = @ID_Intento AND ID_Pregunta = @ID_Pregunta;
        IF @@ROWCOUNT = 0
            INSERT INTO dbo.tblRespuesta (ID_Intento, ID_Pregunta, ID_Opcion)
            VALUES (@ID_Intento, @ID_Pregunta, @ID_Opcion);   -- la FK compuesta valida la opción
    COMMIT TRANSACTION;
END
GO

-- RF15: valida, califica y envía en una sola transacción; un reenvío devuelve el mismo resultado
CREATE PROCEDURE dbo.sp_EnviarIntento
    @ID_Intento INT,
    @ID_Usuario INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @ID_Quiz INT, @Estado VARCHAR(10), @Titular INT, @Total TINYINT,
            @Respondidas INT, @Aciertos INT;

    BEGIN TRANSACTION;
        SELECT @ID_Quiz = ID_Quiz, @Estado = Estado, @Titular = ID_Usuario, @Total = Total
        FROM dbo.tblIntento WITH (UPDLOCK, ROWLOCK)
        WHERE ID_Intento = @ID_Intento;

        IF @ID_Quiz IS NULL OR @Titular <> @ID_Usuario
            THROW 50003, N'El intento no existe o no pertenece al usuario.', 1;

        IF @Estado = 'EN_CURSO'
        BEGIN
            -- ninguna respuesta puede ser de una pregunta de otro quiz
            IF EXISTS (SELECT 1 FROM dbo.tblRespuesta r
                       JOIN dbo.tblPregunta p ON p.ID_Pregunta = r.ID_Pregunta
                       WHERE r.ID_Intento = @ID_Intento AND p.ID_Quiz <> @ID_Quiz)
                THROW 50005, N'Hay respuestas de preguntas que no pertenecen al quiz.', 1;

            -- todas las preguntas del quiz deben estar respondidas
            SELECT @Respondidas = COUNT(*) FROM dbo.tblRespuesta WHERE ID_Intento = @ID_Intento;
            IF @Respondidas <> @Total
                THROW 50006, N'Falta responder una o más preguntas.', 1;

            SELECT @Aciertos = COUNT(*)
            FROM dbo.tblRespuesta r
            JOIN dbo.tblOpcion o ON o.ID_Opcion = r.ID_Opcion
            WHERE r.ID_Intento = @ID_Intento AND o.Correcto = 1;

            UPDATE dbo.tblIntento
            SET Estado      = 'ENVIADO',
                Aciertos    = @Aciertos,
                Puntaje     = CAST(ROUND(100.0 * @Aciertos / @Total, 2) AS DECIMAL(5,2)),
                Recibida_En = SYSUTCDATETIME()
            WHERE ID_Intento = @ID_Intento;
        END
    COMMIT TRANSACTION;

    -- resultado y posición en el ranking (mismo orden que RD07)
    SELECT i.ID_Intento, i.ID_Quiz, i.Aciertos, i.Total, i.Puntaje, i.Recibida_En,
           1 + (SELECT COUNT(*) FROM dbo.tblIntento x
                WHERE x.ID_Quiz = i.ID_Quiz AND x.Estado = 'ENVIADO'
                  AND (x.Puntaje > i.Puntaje
                       OR (x.Puntaje = i.Puntaje AND x.Recibida_En < i.Recibida_En)
                       OR (x.Puntaje = i.Puntaje AND x.Recibida_En = i.Recibida_En
                           AND x.ID_Intento < i.ID_Intento))) AS Posicion
    FROM dbo.tblIntento i
    WHERE i.ID_Intento = @ID_Intento;
END
GO

-- RF08 / RD09: material de lectura para quien tiene un intento EN_CURSO,
-- aunque la publicación ya esté archivada (sin abrir la lectura pública)
CREATE PROCEDURE dbo.sp_ObtenerMaterialIntento
    @ID_Intento INT,
    @ID_Usuario INT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.tblIntento
                   WHERE ID_Intento = @ID_Intento AND ID_Usuario = @ID_Usuario AND Estado = 'EN_CURSO')
        THROW 50007, N'Solo el titular de un intento en curso puede consultar este material.', 1;

    SELECT p.Titulo, p.Cuerpo
    FROM dbo.tblIntento i
    JOIN dbo.tblQuiz q        ON q.ID_Quiz = i.ID_Quiz
    JOIN dbo.tblPublicacion p ON p.ID_Publicacion = q.ID_Publicacion
    WHERE i.ID_Intento = @ID_Intento;

    SELECT f.Autor, f.Titulo, f.URL
    FROM dbo.tblIntento i
    JOIN dbo.tblQuiz q   ON q.ID_Quiz = i.ID_Quiz
    JOIN dbo.tblFuente f ON f.ID_Publicacion = q.ID_Publicacion
    WHERE i.ID_Intento = @ID_Intento;
END
GO

-- RF08 / RD01: publicar solo con al menos una fuente
CREATE PROCEDURE dbo.sp_PublicarPublicacion
    @ID_Publicacion INT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.tblFuente WHERE ID_Publicacion = @ID_Publicacion)
        THROW 50008, N'La publicación necesita al menos una fuente identificable.', 1;
    UPDATE dbo.tblPublicacion
    SET Estado = 'PUBLICADA', Fecha_Publicacion = ISNULL(Fecha_Publicacion, SYSUTCDATETIME())
    WHERE ID_Publicacion = @ID_Publicacion;
END
GO

-- RF12 / RD03: publicar el quiz solo si cada pregunta tiene de 2 a 6 opciones
-- y exactamente una correcta (UX_Opcion_UnaCorrecta impide dos; aquí se exige una)
CREATE PROCEDURE dbo.sp_PublicarQuiz
    @ID_Quiz INT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.tblPregunta WHERE ID_Quiz = @ID_Quiz)
        THROW 50009, N'El quiz necesita al menos una pregunta.', 1;

    IF EXISTS (
        SELECT 1
        FROM dbo.tblPregunta p
        LEFT JOIN dbo.tblOpcion o ON o.ID_Pregunta = p.ID_Pregunta
        WHERE p.ID_Quiz = @ID_Quiz
        GROUP BY p.ID_Pregunta
        HAVING COUNT(o.ID_Opcion) NOT BETWEEN 2 AND 6
            OR SUM(CASE WHEN o.Correcto = 1 THEN 1 ELSE 0 END) <> 1)
        THROW 50010, N'Cada pregunta debe tener de 2 a 6 opciones y exactamente una correcta.', 1;

    UPDATE dbo.tblQuiz SET Estado = 'PUBLICADO' WHERE ID_Quiz = @ID_Quiz;
END
GO

-- RF09: eliminar solo si no hay intentos; si los hay, se debe archivar
CREATE PROCEDURE dbo.sp_EliminarPublicacion
    @ID_Publicacion INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF EXISTS (SELECT 1 FROM dbo.tblIntento i
               JOIN dbo.tblQuiz q ON q.ID_Quiz = i.ID_Quiz
               WHERE q.ID_Publicacion = @ID_Publicacion)
        THROW 50011, N'La publicación tiene intentos; archívela en lugar de eliminarla.', 1;

    BEGIN TRANSACTION;
        DELETE o FROM dbo.tblOpcion o
            JOIN dbo.tblPregunta p ON p.ID_Pregunta = o.ID_Pregunta
            JOIN dbo.tblQuiz q     ON q.ID_Quiz = p.ID_Quiz
            WHERE q.ID_Publicacion = @ID_Publicacion;
        DELETE p FROM dbo.tblPregunta p
            JOIN dbo.tblQuiz q ON q.ID_Quiz = p.ID_Quiz
            WHERE q.ID_Publicacion = @ID_Publicacion;
        DELETE FROM dbo.tblQuiz   WHERE ID_Publicacion = @ID_Publicacion;
        DELETE FROM dbo.tblFuente WHERE ID_Publicacion = @ID_Publicacion;
        DELETE FROM dbo.tblPublicacion WHERE ID_Publicacion = @ID_Publicacion;
    COMMIT TRANSACTION;
END
GO

/*  6. TRIGGERS
   La API identifica al administrador en cada conexión con:
       EXEC sp_set_session_context @key = N'ID_Usuario', @value = <id>; */

-- RD08: no se cambian preguntas ni opciones de un quiz congelado
CREATE TRIGGER dbo.trg_Pregunta_Congelamiento ON dbo.tblPregunta
AFTER INSERT, UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1
               FROM (SELECT ID_Quiz FROM inserted UNION SELECT ID_Quiz FROM deleted) x
               JOIN dbo.tblQuiz q ON q.ID_Quiz = x.ID_Quiz
               WHERE q.Congelado_En IS NOT NULL)
        THROW 50012, N'El quiz está congelado: ya tiene intentos puntuables.', 1;
END
GO

CREATE TRIGGER dbo.trg_Opcion_Congelamiento ON dbo.tblOpcion
AFTER INSERT, UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1
               FROM (SELECT ID_Pregunta FROM inserted UNION SELECT ID_Pregunta FROM deleted) x
               JOIN dbo.tblPregunta p ON p.ID_Pregunta = x.ID_Pregunta
               JOIN dbo.tblQuiz q     ON q.ID_Quiz = p.ID_Quiz
               WHERE q.Congelado_En IS NOT NULL)
        THROW 50012, N'El quiz está congelado: ya tiene intentos puntuables.', 1;
END
GO

-- RF18: auditoría de las seis entidades administrativas
CREATE TRIGGER dbo.trg_Categoria_Auditoria ON dbo.tblCategoria
AFTER INSERT, UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;
    DECLARE @Usuario INT = CAST(SESSION_CONTEXT(N'ID_Usuario') AS INT);
    IF @Usuario IS NULL THROW 50020, N'Falta identificar al administrador en la sesión.', 1;
    INSERT INTO dbo.tblRegistroAdministrativo (ID_Usuario, Accion, Entidad, ID_Entidad, Detalle)
    SELECT @Usuario,
           CASE WHEN d.ID_Categoria IS NULL THEN 'CREACION'
                WHEN i.ID_Categoria IS NULL THEN 'ELIMINACION' ELSE 'MODIFICACION' END,
           'CATEGORIA', COALESCE(i.ID_Categoria, d.ID_Categoria), COALESCE(i.Nombre, d.Nombre)
    FROM inserted i FULL OUTER JOIN deleted d ON d.ID_Categoria = i.ID_Categoria;
END
GO

CREATE TRIGGER dbo.trg_Publicacion_Auditoria ON dbo.tblPublicacion
AFTER INSERT, UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;
    DECLARE @Usuario INT = CAST(SESSION_CONTEXT(N'ID_Usuario') AS INT);
    IF @Usuario IS NULL THROW 50020, N'Falta identificar al administrador en la sesión.', 1;
    INSERT INTO dbo.tblRegistroAdministrativo (ID_Usuario, Accion, Entidad, ID_Entidad, Detalle)
    SELECT @Usuario,
           CASE WHEN d.ID_Publicacion IS NULL THEN 'CREACION'
                WHEN i.ID_Publicacion IS NULL THEN 'ELIMINACION'
                WHEN i.Estado = 'PUBLICADA' AND d.Estado <> 'PUBLICADA' THEN 'PUBLICACION'
                WHEN i.Estado = 'ARCHIVADA' AND d.Estado <> 'ARCHIVADA' THEN 'ARCHIVO'
                ELSE 'MODIFICACION' END,
           'PUBLICACION', COALESCE(i.ID_Publicacion, d.ID_Publicacion), COALESCE(i.Titulo, d.Titulo)
    FROM inserted i FULL OUTER JOIN deleted d ON d.ID_Publicacion = i.ID_Publicacion;
END
GO

CREATE TRIGGER dbo.trg_Fuente_Auditoria ON dbo.tblFuente
AFTER INSERT, UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;
    DECLARE @Usuario INT = CAST(SESSION_CONTEXT(N'ID_Usuario') AS INT);
    IF @Usuario IS NULL THROW 50020, N'Falta identificar al administrador en la sesión.', 1;
    INSERT INTO dbo.tblRegistroAdministrativo (ID_Usuario, Accion, Entidad, ID_Entidad, Detalle)
    SELECT @Usuario,
           CASE WHEN d.ID_Fuente IS NULL THEN 'CREACION'
                WHEN i.ID_Fuente IS NULL THEN 'ELIMINACION' ELSE 'MODIFICACION' END,
           'FUENTE', COALESCE(i.ID_Fuente, d.ID_Fuente), LEFT(COALESCE(i.Titulo, d.Titulo), 400)
    FROM inserted i FULL OUTER JOIN deleted d ON d.ID_Fuente = i.ID_Fuente;
END
GO

CREATE TRIGGER dbo.trg_Quiz_Auditoria ON dbo.tblQuiz
AFTER INSERT, UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;
    -- congelar el quiz lo hace el sistema al iniciar un intento: no es una acción administrativa
    IF EXISTS (SELECT 1 FROM inserted) AND EXISTS (SELECT 1 FROM deleted)
       AND NOT UPDATE(Titulo) AND NOT UPDATE(Estado) AND NOT UPDATE(ID_Publicacion) RETURN;
    DECLARE @Usuario INT = CAST(SESSION_CONTEXT(N'ID_Usuario') AS INT);
    IF @Usuario IS NULL THROW 50020, N'Falta identificar al administrador en la sesión.', 1;
    INSERT INTO dbo.tblRegistroAdministrativo (ID_Usuario, Accion, Entidad, ID_Entidad, Detalle)
    SELECT @Usuario,
           CASE WHEN d.ID_Quiz IS NULL THEN 'CREACION'
                WHEN i.ID_Quiz IS NULL THEN 'ELIMINACION'
                WHEN i.Estado = 'PUBLICADO' AND d.Estado <> 'PUBLICADO' THEN 'PUBLICACION'
                WHEN i.Estado = 'ARCHIVADO' AND d.Estado <> 'ARCHIVADO' THEN 'ARCHIVO'
                ELSE 'MODIFICACION' END,
           'QUIZ', COALESCE(i.ID_Quiz, d.ID_Quiz), COALESCE(i.Titulo, d.Titulo)
    FROM inserted i FULL OUTER JOIN deleted d ON d.ID_Quiz = i.ID_Quiz;
END
GO

CREATE TRIGGER dbo.trg_Pregunta_Auditoria ON dbo.tblPregunta
AFTER INSERT, UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;
    DECLARE @Usuario INT = CAST(SESSION_CONTEXT(N'ID_Usuario') AS INT);
    IF @Usuario IS NULL THROW 50020, N'Falta identificar al administrador en la sesión.', 1;
    INSERT INTO dbo.tblRegistroAdministrativo (ID_Usuario, Accion, Entidad, ID_Entidad, Detalle)
    SELECT @Usuario,
           CASE WHEN d.ID_Pregunta IS NULL THEN 'CREACION'
                WHEN i.ID_Pregunta IS NULL THEN 'ELIMINACION' ELSE 'MODIFICACION' END,
           'PREGUNTA', COALESCE(i.ID_Pregunta, d.ID_Pregunta), LEFT(COALESCE(i.Enunciado, d.Enunciado), 400)
    FROM inserted i FULL OUTER JOIN deleted d ON d.ID_Pregunta = i.ID_Pregunta;
END
GO

CREATE TRIGGER dbo.trg_Opcion_Auditoria ON dbo.tblOpcion
AFTER INSERT, UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;
    DECLARE @Usuario INT = CAST(SESSION_CONTEXT(N'ID_Usuario') AS INT);
    IF @Usuario IS NULL THROW 50020, N'Falta identificar al administrador en la sesión.', 1;
    INSERT INTO dbo.tblRegistroAdministrativo (ID_Usuario, Accion, Entidad, ID_Entidad, Detalle)
    SELECT @Usuario,
           CASE WHEN d.ID_Opcion IS NULL THEN 'CREACION'
                WHEN i.ID_Opcion IS NULL THEN 'ELIMINACION' ELSE 'MODIFICACION' END,
           'OPCION', COALESCE(i.ID_Opcion, d.ID_Opcion), LEFT(COALESCE(i.Texto, d.Texto), 400)
    FROM inserted i FULL OUTER JOIN deleted d ON d.ID_Opcion = i.ID_Opcion;
END
GO

/* ---------------------------------------------------------------------
   7. SEGURIDAD: mínimo privilegio
   --------------------------------------------------------------------- */
CREATE ROLE rol_aplicacion;
CREATE ROLE rol_lectura;
GO
-- la API administra contenido, cuentas y sesiones...
GRANT SELECT, INSERT, UPDATE, DELETE ON dbo.tblCategoria   TO rol_aplicacion;
GRANT SELECT, INSERT, UPDATE, DELETE ON dbo.tblPublicacion TO rol_aplicacion;
GRANT SELECT, INSERT, UPDATE, DELETE ON dbo.tblFuente      TO rol_aplicacion;
GRANT SELECT, INSERT, UPDATE, DELETE ON dbo.tblQuiz        TO rol_aplicacion;
GRANT SELECT, INSERT, UPDATE, DELETE ON dbo.tblPregunta    TO rol_aplicacion;
GRANT SELECT, INSERT, UPDATE, DELETE ON dbo.tblOpcion      TO rol_aplicacion;
GRANT SELECT, INSERT, UPDATE         ON dbo.tblUsuario     TO rol_aplicacion;
GRANT SELECT, INSERT, UPDATE         ON dbo.tblSesion      TO rol_aplicacion;
-- ...pero no puede descongelar un quiz ni escribir intentos, respuestas o el registro
DENY  UPDATE (Congelado_En) ON dbo.tblQuiz TO rol_aplicacion;
GRANT SELECT ON dbo.tblIntento                TO rol_aplicacion;
GRANT SELECT ON dbo.tblRespuesta              TO rol_aplicacion;
GRANT SELECT ON dbo.tblRegistroAdministrativo TO rol_aplicacion;
GRANT SELECT ON dbo.vw_PublicacionesPublicadas TO rol_aplicacion;
GRANT SELECT ON dbo.vw_RankingQuiz             TO rol_aplicacion;
GRANT EXECUTE ON dbo.sp_IniciarOReanudarIntento TO rol_aplicacion;
GRANT EXECUTE ON dbo.sp_GuardarRespuesta        TO rol_aplicacion;
GRANT EXECUTE ON dbo.sp_EnviarIntento           TO rol_aplicacion;
GRANT EXECUTE ON dbo.sp_ObtenerMaterialIntento  TO rol_aplicacion;
GRANT EXECUTE ON dbo.sp_PublicarPublicacion     TO rol_aplicacion;
GRANT EXECUTE ON dbo.sp_PublicarQuiz            TO rol_aplicacion;
GRANT EXECUTE ON dbo.sp_EliminarPublicacion     TO rol_aplicacion;
-- reportes: solo vistas, sin correos ni hashes (RD11)
GRANT SELECT ON dbo.vw_PublicacionesPublicadas TO rol_lectura;
GRANT SELECT ON dbo.vw_RankingQuiz             TO rol_lectura;
GO
-- usuarios de demostración sin inicio de sesión; en producción los roles
-- se asignan a las identidades del servicio
CREATE USER blog_api      WITHOUT LOGIN;
CREATE USER blog_reportes WITHOUT LOGIN;
CREATE USER blog_respaldo WITHOUT LOGIN;
ALTER ROLE rol_aplicacion    ADD MEMBER blog_api;
ALTER ROLE rol_lectura       ADD MEMBER blog_reportes;
ALTER ROLE db_backupoperator ADD MEMBER blog_respaldo;
GO

/* 8. DATOS DE PRUEBA
   1 administrador, 5 000 estudiantes, 5 categorías, 100 publicaciones,
   100 quizzes de 10 preguntas con 4 opciones y 50 000 intentos enviados
   (500 por quiz). Tarda menos de un minuto. */
SET NOCOUNT ON;
INSERT INTO dbo.tblUsuario (Alias, Correo, Hash_Contrasena, Rol, Aceptacion_Privacidad_En)
VALUES (N'Equipo Marea', N'admin@marea.example', '$argon2id$v=19$m=19456,t=2,p=1$prueba', 'ADMINISTRADOR', SYSUTCDATETIME());
DECLARE @Admin INT = SCOPE_IDENTITY();
EXEC sp_set_session_context @key = N'ID_Usuario', @value = @Admin;   -- autor de la carga

;WITH n AS (SELECT TOP (5000) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS k
            FROM sys.all_objects a CROSS JOIN sys.all_objects b)
INSERT INTO dbo.tblUsuario (Alias, Correo, Hash_Contrasena, Rol, Aceptacion_Privacidad_En)
SELECT CONCAT(N'Estudiante', k), CONCAT(N'estudiante', k, N'@marea.example'),
       '$argon2id$v=19$m=19456,t=2,p=1$prueba', 'ESTUDIANTE', SYSUTCDATETIME()
FROM n;

INSERT INTO dbo.tblCategoria (Nombre)
VALUES (N'Contaminación marina'), (N'Ecosistemas costeros'), (N'Acidificación oceánica'),
       (N'Pesca sostenible'), (N'Áreas marinas protegidas');

;WITH n AS (SELECT TOP (100) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS k FROM sys.all_objects)
INSERT INTO dbo.tblPublicacion (ID_Categoria, ID_Usuario, Titulo, Cuerpo, Estado, Fecha_Publicacion)
SELECT ((k - 1) % 5) + 1, @Admin, CONCAT(N'Publicación de prueba ', k),
       REPLICATE(N'Texto de divulgación sobre conservación marina. ', 40),
       'PUBLICADA', DATEADD(DAY, -k, SYSUTCDATETIME())
FROM n;

INSERT INTO dbo.tblFuente (ID_Publicacion, Autor, Titulo, URL, Fecha_Consulta)
SELECT ID_Publicacion, N'Naciones Unidas', N'Objetivo 14: Vida submarina',
       N'https://www.un.org/sustainabledevelopment/es/oceans/', '2026-10-07'
FROM dbo.tblPublicacion;

INSERT INTO dbo.tblQuiz (ID_Publicacion, Titulo)
SELECT ID_Publicacion, CONCAT(N'Quiz de ', Titulo) FROM dbo.tblPublicacion;

;WITH n AS (SELECT TOP (10) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS k FROM sys.all_objects)
INSERT INTO dbo.tblPregunta (ID_Quiz, Enunciado, Explicacion, Orden)
SELECT q.ID_Quiz, CONCAT(N'Pregunta ', n.k, N' del quiz ', q.ID_Quiz),
       N'Explicación de la respuesta correcta.', n.k
FROM dbo.tblQuiz q CROSS JOIN n;

;WITH n AS (SELECT TOP (4) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS k FROM sys.all_objects)
INSERT INTO dbo.tblOpcion (ID_Pregunta, Texto, Correcto, Orden)
SELECT p.ID_Pregunta, CONCAT(N'Opción ', n.k),
       CASE WHEN n.k = ((p.ID_Pregunta % 4) + 1) THEN 1 ELSE 0 END, n.k
FROM dbo.tblPregunta p CROSS JOIN n;

-- publicar los quizzes con el procedimiento (valida opciones y clave correcta)
DECLARE @q INT = 1;
WHILE @q <= 100
BEGIN
    EXEC dbo.sp_PublicarQuiz @ID_Quiz = @q;
    SET @q += 1;
END

-- 500 intentos por quiz; se congelan los quizzes como lo haría sp_IniciarOReanudarIntento
UPDATE dbo.tblQuiz SET Congelado_En = SYSUTCDATETIME();
;WITH n AS (SELECT TOP (500) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS k
            FROM sys.all_objects a CROSS JOIN sys.all_objects b)
INSERT INTO dbo.tblIntento (ID_Quiz, ID_Usuario, Total, Iniciado_En)
SELECT q.ID_Quiz, u.ID_Usuario, 10, DATEADD(MINUTE, -n.k, SYSUTCDATETIME())
FROM dbo.tblQuiz q
CROSS JOIN n
JOIN dbo.tblUsuario u ON u.Alias = CONCAT(N'Estudiante', ((q.ID_Quiz - 1) * 500 + n.k - 1) % 5000 + 1);

INSERT INTO dbo.tblRespuesta (ID_Intento, ID_Pregunta, ID_Opcion)
SELECT i.ID_Intento, p.ID_Pregunta, o.ID_Opcion
FROM dbo.tblIntento i
JOIN dbo.tblPregunta p ON p.ID_Quiz = i.ID_Quiz
JOIN dbo.tblOpcion  o ON o.ID_Pregunta = p.ID_Pregunta
                     AND o.Orden = ((i.ID_Intento + p.Orden) % 4) + 1;

;WITH a AS (SELECT r.ID_Intento, COUNT(*) AS Ac
            FROM dbo.tblRespuesta r JOIN dbo.tblOpcion o ON o.ID_Opcion = r.ID_Opcion
            WHERE o.Correcto = 1 GROUP BY r.ID_Intento)
UPDATE i
SET Estado = 'ENVIADO',
    Aciertos = ISNULL(a.Ac, 0),
    Puntaje = CAST(ROUND(100.0 * ISNULL(a.Ac, 0) / i.Total, 2) AS DECIMAL(5,2)),
    Recibida_En = DATEADD(SECOND, i.ID_Intento, '2026-11-01')
FROM dbo.tblIntento i LEFT JOIN a ON a.ID_Intento = i.ID_Intento;

-- un quiz sin intentos para probar el editor
INSERT INTO dbo.tblPublicacion (ID_Categoria, ID_Usuario, Titulo, Cuerpo)
VALUES (1, @Admin, N'Borrador sin quiz congelado', N'Texto en preparación.');
INSERT INTO dbo.tblQuiz (ID_Publicacion, Titulo) VALUES (SCOPE_IDENTITY(), N'Quiz en borrador');
DECLARE @QuizBorrador INT = SCOPE_IDENTITY();
INSERT INTO dbo.tblPregunta (ID_Quiz, Enunciado, Explicacion, Orden)
VALUES (@QuizBorrador, N'¿Qué meta del ODS 14 trata la acidificación?', N'La meta 14.3 trata la acidificación de los océanos.', 1);
DECLARE @PreguntaBorrador INT = SCOPE_IDENTITY();
INSERT INTO dbo.tblOpcion (ID_Pregunta, Texto, Correcto, Orden)
VALUES (@PreguntaBorrador, N'Meta 14.3', 1, 1), (@PreguntaBorrador, N'Meta 14.1', 0, 2);
GO

SELECT 'tblUsuario' AS Tabla, COUNT(*) AS Filas FROM dbo.tblUsuario
UNION ALL SELECT 'tblPublicacion', COUNT(*) FROM dbo.tblPublicacion
UNION ALL SELECT 'tblQuiz', COUNT(*) FROM dbo.tblQuiz
UNION ALL SELECT 'tblPregunta', COUNT(*) FROM dbo.tblPregunta
UNION ALL SELECT 'tblOpcion', COUNT(*) FROM dbo.tblOpcion
UNION ALL SELECT 'tblIntento', COUNT(*) FROM dbo.tblIntento
UNION ALL SELECT 'tblRespuesta', COUNT(*) FROM dbo.tblRespuesta
UNION ALL SELECT 'tblRegistroAdministrativo', COUNT(*) FROM dbo.tblRegistroAdministrativo;
GO

/* 9. PRUEBAS DE LAS REGLAS (cada bloque debe mostrar el mensaje de error) */
PRINT '--- Prueba 1: segundo intento del mismo estudiante en el mismo quiz';
DECLARE @u INT = (SELECT ID_Usuario FROM dbo.tblUsuario WHERE Alias = N'Estudiante1');
EXEC dbo.sp_IniciarOReanudarIntento @ID_Usuario = @u, @ID_Quiz = 1;   -- devuelve el intento existente
BEGIN TRY
    INSERT INTO dbo.tblIntento (ID_Quiz, ID_Usuario, Total) VALUES (1, @u, 10);
END TRY
BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; PRINT CONCAT('Rechazado: ', ERROR_MESSAGE()); END CATCH;
GO
PRINT '--- Prueba 2: modificar una pregunta de un quiz congelado';
EXEC sp_set_session_context @key = N'ID_Usuario', @value = 1;
BEGIN TRY
    UPDATE dbo.tblPregunta SET Enunciado = N'Cambio' WHERE ID_Pregunta = 1;
END TRY
BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; PRINT CONCAT('Rechazado: ', ERROR_MESSAGE()); END CATCH;
GO
PRINT '--- Prueba 3: puntaje incoherente con los aciertos';
BEGIN TRY
    UPDATE dbo.tblIntento SET Puntaje = 100
    WHERE ID_Intento = (SELECT TOP (1) ID_Intento FROM dbo.tblIntento WHERE Aciertos < Total);
END TRY
BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; PRINT CONCAT('Rechazado: ', ERROR_MESSAGE()); END CATCH;
GO
PRINT '--- Prueba 4: dos opciones correctas en la misma pregunta';
BEGIN TRY
    INSERT INTO dbo.tblOpcion (ID_Pregunta, Texto, Correcto, Orden)
    SELECT TOP (1) p.ID_Pregunta, N'Otra correcta', 1, 5
    FROM dbo.tblPregunta p JOIN dbo.tblQuiz q ON q.ID_Quiz = p.ID_Quiz WHERE q.Congelado_En IS NULL;
END TRY
BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; PRINT CONCAT('Rechazado: ', ERROR_MESSAGE()); END CATCH;
GO
PRINT '--- Prueba 5: enviar un intento nuevo sin responder todas las preguntas';
DECLARE @u2 INT = (SELECT ID_Usuario FROM dbo.tblUsuario WHERE Alias = N'Estudiante4999');
DECLARE @quizSinIntento INT = (SELECT TOP (1) q.ID_Quiz FROM dbo.tblQuiz q
                               WHERE q.Estado = 'PUBLICADO'
                                 AND NOT EXISTS (SELECT 1 FROM dbo.tblIntento i WHERE i.ID_Quiz = q.ID_Quiz AND i.ID_Usuario = @u2));
EXEC dbo.sp_IniciarOReanudarIntento @ID_Usuario = @u2, @ID_Quiz = @quizSinIntento;
DECLARE @nuevo INT = (SELECT ID_Intento FROM dbo.tblIntento WHERE ID_Usuario = @u2 AND ID_Quiz = @quizSinIntento);
BEGIN TRY
    EXEC dbo.sp_EnviarIntento @ID_Intento = @nuevo, @ID_Usuario = @u2;
END TRY
BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; PRINT CONCAT('Rechazado: ', ERROR_MESSAGE()); END CATCH;
PRINT '--- Prueba 6: responder con una pregunta de otro quiz';
DECLARE @ajena INT = (SELECT TOP (1) ID_Pregunta FROM dbo.tblPregunta WHERE ID_Quiz <> @quizSinIntento);
DECLARE @opAjena INT = (SELECT TOP (1) ID_Opcion FROM dbo.tblOpcion WHERE ID_Pregunta = @ajena);
BEGIN TRY
    EXEC dbo.sp_GuardarRespuesta @ID_Intento = @nuevo, @ID_Usuario = @u2, @ID_Pregunta = @ajena, @ID_Opcion = @opAjena;
END TRY
BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; PRINT CONCAT('Rechazado: ', ERROR_MESSAGE()); END CATCH;
GO
PRINT '--- Prueba 7: la auditoría registra cambios en categorías, fuentes, preguntas y opciones';
SELECT Entidad, Accion, COUNT(*) AS Registros
FROM dbo.tblRegistroAdministrativo
GROUP BY Entidad, Accion
ORDER BY Entidad, Accion;
GO

/* 10. MEDICIÓN DE ÍNDICES
   Ver la pestaña «Mensajes»: logical reads (páginas de 8 KB leídas),
   CPU time y elapsed time. Cada consulta se ejecuta primero forzando el
   índice agrupado (sin el índice no agrupado) y luego sin pista. */
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
GO
PRINT '=== A1. Ranking del quiz 50 SIN índice no agrupado';
SELECT TOP (50) u.Alias, i.Puntaje, i.Recibida_En
FROM dbo.tblIntento i WITH (INDEX(PK_tblIntento))
JOIN dbo.tblUsuario u ON u.ID_Usuario = i.ID_Usuario
WHERE i.ID_Quiz = 50 AND i.Estado = 'ENVIADO'
ORDER BY i.Puntaje DESC, i.Recibida_En ASC, i.ID_Intento ASC;
GO
PRINT '=== A2. Ranking del quiz 50 CON IX_Intento_Ranking';
SELECT TOP (50) u.Alias, i.Puntaje, i.Recibida_En
FROM dbo.tblIntento i
JOIN dbo.tblUsuario u ON u.ID_Usuario = i.ID_Usuario
WHERE i.ID_Quiz = 50 AND i.Estado = 'ENVIADO'
ORDER BY i.Puntaje DESC, i.Recibida_En ASC, i.ID_Intento ASC;
GO
PRINT '=== B1. Publicaciones de una categoría SIN índice no agrupado';
SELECT ID_Publicacion, Titulo, Fecha_Publicacion
FROM dbo.tblPublicacion WITH (INDEX(PK_tblPublicacion))
WHERE Estado = 'PUBLICADA' AND ID_Categoria = 2
ORDER BY Fecha_Publicacion DESC;
GO
PRINT '=== B2. Publicaciones de una categoría CON IX_Publicacion_Estado_Categoria';
SELECT ID_Publicacion, Titulo, Fecha_Publicacion
FROM dbo.tblPublicacion
WHERE Estado = 'PUBLICADA' AND ID_Categoria = 2
ORDER BY Fecha_Publicacion DESC;
GO
SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO
-- espacio que ocupa cada índice
SELECT OBJECT_NAME(ps.object_id) AS Tabla, i.name AS Indice, i.type_desc AS Tipo,
       ps.used_page_count AS Paginas, ps.used_page_count * 8 AS KB, ps.row_count AS Filas
FROM sys.dm_db_partition_stats ps
JOIN sys.indexes i ON i.object_id = ps.object_id AND i.index_id = ps.index_id
WHERE OBJECT_NAME(ps.object_id) IN ('tblIntento', 'tblPublicacion', 'tblOpcion', 'tblRegistroAdministrativo')
ORDER BY Tabla, Indice;
-- uso de cada índice desde que se inició el servicio
SELECT OBJECT_NAME(s.object_id) AS Tabla, i.name AS Indice,
       s.user_seeks AS Busquedas, s.user_scans AS Recorridos, s.user_lookups AS Consultas_Clave
FROM sys.dm_db_index_usage_stats s
JOIN sys.indexes i ON i.object_id = s.object_id AND i.index_id = s.index_id
WHERE s.database_id = DB_ID() AND OBJECT_NAME(s.object_id) IN ('tblIntento', 'tblPublicacion')
ORDER BY Tabla, Indice;
GO

/* 11. RESPALDO (RNF07)
   Sin ruta: SQL Server guarda los archivos en su carpeta de respaldos.
   En producción el completo se programa diario a las 02:00 y el de
   registro cada hora (Agente SQL Server o el Programador de tareas).*/
BACKUP DATABASE BlogConservacionMarina
    TO DISK = N'BlogConservacionMarina_completo.bak'
    WITH INIT, CHECKSUM, NAME = N'Respaldo completo';
RESTORE VERIFYONLY FROM DISK = N'BlogConservacionMarina_completo.bak' WITH CHECKSUM;
BACKUP LOG BlogConservacionMarina
    TO DISK = N'BlogConservacionMarina_registro.trn'
    WITH INIT, CHECKSUM, NAME = N'Respaldo del registro';
GO
