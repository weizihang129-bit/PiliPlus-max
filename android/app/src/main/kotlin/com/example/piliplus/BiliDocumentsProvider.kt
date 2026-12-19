package com.example.piliplus

import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.ProviderInfo
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Bundle
import android.os.CancellationSignal
import android.os.ParcelFileDescriptor
import android.provider.DocumentsContract
import android.provider.DocumentsProvider
import android.system.Os
import android.system.OsConstants
import android.webkit.MimeTypeMap
import java.io.File
import java.io.FileNotFoundException

/// https://github.com/BiliRoamingX/BiliRoamingX
class BiliDocumentsProvider : DocumentsProvider() {
    private var packageName: String = ""
    private var dataDir: File? = null
    private var deDataDir: File? = null
    private var exDataDir: File? = null
    private var obbDir: File? = null

    private val defaultRootProjection = arrayOf(
        DocumentsContract.Root.COLUMN_ROOT_ID,
        DocumentsContract.Root.COLUMN_MIME_TYPES,
        DocumentsContract.Root.COLUMN_FLAGS,
        DocumentsContract.Root.COLUMN_ICON,
        DocumentsContract.Root.COLUMN_TITLE,
        DocumentsContract.Root.COLUMN_SUMMARY,
        DocumentsContract.Root.COLUMN_DOCUMENT_ID,
    )

    private val defaultDocumentProjection = arrayOf(
        DocumentsContract.Document.COLUMN_DOCUMENT_ID,
        DocumentsContract.Document.COLUMN_MIME_TYPE,
        DocumentsContract.Document.COLUMN_DISPLAY_NAME,
        DocumentsContract.Document.COLUMN_LAST_MODIFIED,
        DocumentsContract.Document.COLUMN_FLAGS,
        DocumentsContract.Document.COLUMN_SIZE,
        COLUMN_MT_PATH,
        COLUMN_MT_EXTRAS
    )

    override fun onCreate() = true

    @SuppressLint("SdCardPath")
    override fun attachInfo(context: Context, info: ProviderInfo?) {
        super.attachInfo(context, info)
        this.packageName = context.packageName
        val dir = context.filesDir.parentFile
        this.dataDir = dir
        val dirPath = dir?.path.orEmpty()
        if (dirPath.startsWith("/data/user/"))
            deDataDir = File("/data/user_de/" + dirPath.substring(11))
        this.exDataDir = context.getExternalFilesDir(null)?.parentFile
        this.obbDir = context.obbDir
    }

    override fun queryRoots(projection: Array<out String>?): Cursor {
        val context = context!!
        val appInfo = context.applicationInfo
        val appName = appInfo.loadLabel(context.packageManager).toString()
        return MatrixCursor(projection ?: defaultRootProjection).apply {
            newRow().apply {
                add(DocumentsContract.Root.COLUMN_ROOT_ID, packageName)
                add(DocumentsContract.Root.COLUMN_DOCUMENT_ID, packageName)
                add(DocumentsContract.Root.COLUMN_SUMMARY, packageName)
                val flags =
                    DocumentsContract.Root.FLAG_SUPPORTS_CREATE or DocumentsContract.Root.FLAG_LOCAL_ONLY or DocumentsContract.Root.FLAG_SUPPORTS_IS_CHILD
                add(DocumentsContract.Root.COLUMN_FLAGS, flags)
                add(DocumentsContract.Root.COLUMN_TITLE, appName)
                add(DocumentsContract.Root.COLUMN_MIME_TYPES, "*/*")
                add(DocumentsContract.Root.COLUMN_ICON, appInfo.icon)
            }
        }
    }

    override fun queryDocument(documentId: String, projection: Array<out String>?): Cursor {
        return MatrixCursor(projection ?: defaultDocumentProjection)
            .appendFileInfo(documentId, null)
    }

    override fun queryChildDocuments(
        parentDocumentId: String,
        projection: Array<out String>?,
        sortOrder: String?
    ): Cursor {
        val cursor = MatrixCursor(projection ?: defaultDocumentProjection)
        val file = retrieveFile(parentDocumentId, true)
        if (file == null) {
            if (dataDir.let { it != null && it.isDirectory })
                cursor.appendFileInfo(parentDocumentId.appendChild(LABEL_DATA_DIR), dataDir)
            if (deDataDir.let { it != null && it.isDirectory })
                cursor.appendFileInfo(parentDocumentId.appendChild(LABEL_DE_DATA_DIR), deDataDir)
            if (exDataDir.let { it != null && it.isDirectory })
                cursor.appendFileInfo(parentDocumentId.appendChild(LABEL_EX_DATA_DIR), exDataDir)
            if (obbDir.let { it != null && it.isDirectory })
                cursor.appendFileInfo(parentDocumentId.appendChild(LABEL_OBB_DIR), obbDir)
        } else if (file.isDirectory) {
            file.listFiles()?.forEach {
                if (isInAllowedRoots(it)) {
                    cursor.appendFileInfo(parentDocumentId.appendChild(it.name), it)
                }
            }
        }
        return cursor
    }

    override fun openDocument(
        documentId: String,
        mode: String,
        signal: CancellationSignal?
    ): ParcelFileDescriptor {
        return retrieveFile(documentId, false)?.let {
            ParcelFileDescriptor.open(it, ParcelFileDescriptor.parseMode(mode))
        } ?: throw FileNotFoundException("$documentId not found")
    }

    override fun isChildDocument(parentDocumentId: String, documentId: String): Boolean {
        return try {
            if (parentDocumentId == packageName) {
                return documentId != packageName && retrieveFile(documentId, false) != null
            }
            val parentFile = retrieveFile(parentDocumentId, false) ?: return false
            val childFile = retrieveFile(documentId, false) ?: return false
            val parentPath = parentFile.canonicalFile.path
            val childPath = childFile.canonicalFile.path
            childPath != parentPath && childPath.startsWith(parentPath + File.separator)
        } catch (_: Exception) {
            false
        }
    }

    override fun createDocument(
        parentDocumentId: String,
        mimeType: String,
        displayName: String
    ): String {
        if (!isValidDisplayName(displayName)) {
            throw FileNotFoundException("Invalid display name: $displayName")
        }
        val dir = retrieveFile(parentDocumentId, true)
        if (dir != null && dir.isDirectory) {
            val isDir = DocumentsContract.Document.MIME_TYPE_DIR == mimeType
            var name = displayName
            var file = File(dir, name)
            if (!isWithin(dir, file)) {
                throw FileNotFoundException("Invalid target path")
            }
            var i = 2
            while (file.exists()) {
                name = "$displayName (${i++})"
                if (!isValidDisplayName(name)) {
                    throw FileNotFoundException("Failed to create document in $parentDocumentId")
                }
                file = File(dir, name)
                if (!isWithin(dir, file)) {
                    throw FileNotFoundException("Invalid target path")
                }
            }
            try {
                if ((if (isDir) file.mkdirs() else file.createNewFile())) {
                    return parentDocumentId.appendChild(file.name)
                }
            } catch (_: Exception) {
            }
        }
        throw FileNotFoundException("Failed to create document in $parentDocumentId with name $displayName")
    }

    override fun removeDocument(documentId: String, parentDocumentId: String) {
        deleteDocument(documentId)
    }

    override fun deleteDocument(documentId: String) {
        val file = retrieveFile(documentId, true)
        if (file == null || isRootDir(file) || !deleteRecursivelyNoFollow(file)) {
            throw FileNotFoundException("Failed to delete document $documentId")
        }
    }

    override fun moveDocument(
        sourceDocumentId: String,
        sourceParentDocumentId: String,
        targetParentDocumentId: String
    ): String {
        val sourceFile = retrieveFile(sourceDocumentId, true)
        val targetDir = retrieveFile(targetParentDocumentId, true)
        if (sourceFile != null && targetDir != null &&
            targetDir.isDirectory && !isRootDir(sourceFile)
        ) {
            val targetFile = File(targetDir, sourceFile.name)
            if (isWithin(targetDir, targetFile) &&
                !targetFile.exists() && sourceFile.renameTo(targetFile)
            ) {
                return targetParentDocumentId.appendChild(targetFile.name)
            }
        }
        throw FileNotFoundException("Failed move document $sourceDocumentId to $targetParentDocumentId")
    }

    override fun renameDocument(documentId: String, displayName: String): String {
        if (!isValidDisplayName(displayName)) {
            throw FileNotFoundException("Invalid display name: $displayName")
        }
        val file = retrieveFile(documentId, true)
        if (file == null || isRootDir(file)) {
            throw FileNotFoundException("Failed to rename document $documentId with name $displayName")
        }
        val parent = file.parentFile
        if (parent == null) {
            throw FileNotFoundException("Failed to rename document $documentId with name $displayName")
        }
        val target = File(parent, displayName)
        if (!isWithin(parent, target) || target.exists() || !file.renameTo(target)) {
            throw FileNotFoundException("Failed to rename document $documentId with name $displayName")
        }
        return documentId.substringBeforeLast('/').appendChild(displayName)
    }

    override fun getDocumentType(documentId: String): String {
        return retrieveFile(documentId, true)?.mimeType
            ?: throw FileNotFoundException("$documentId not found")
    }

    override fun call(method: String, arg: String?, extras: Bundle?): Bundle? {
        val superResult = super.call(method, arg, extras)
        if (superResult != null || !method.startsWith("mt:") || extras == null)
            return superResult
        val documentId = extras.parcelable<Uri>("uri")?.let {
            DocumentsContract.getDocumentId(it)
        } ?: return Bundle().apply {
            putBoolean("result", false)
            putString("message", "not found documentId")
        }
        when (method) {
            "mt:setPermissions" -> try {
                val file = retrieveFile(documentId, true)
                    ?: return Bundle().apply { putBoolean("result", false) }
                if (isRootDir(file)) {
                    return Bundle().apply {
                        putBoolean("result", false)
                        putString("message", "permission denied for root directory")
                    }
                }
                Os.chmod(file.path, extras.getInt("permissions"))
                return Bundle().apply { putBoolean("result", true) }
            } catch (e: Exception) {
                return Bundle().apply {
                    putBoolean("result", false)
                    putString("message", e.message)
                }
            }

            "mt:createSymlink" -> try {
                val file = retrieveFile(documentId, false)
                    ?: return Bundle().apply { putBoolean("result", false) }
                if (isRootDir(file)) {
                    return Bundle().apply {
                        putBoolean("result", false)
                        putString("message", "permission denied for root directory")
                    }
                }
                val rawTarget = extras.getString("path")
                if (rawTarget.isNullOrEmpty() || rawTarget.contains('\u0000')) {
                    return Bundle().apply {
                        putBoolean("result", false)
                        putString("message", "invalid symlink target")
                    }
                }
                val targetFile = File(rawTarget)
                if (!targetFile.isAbsolute) {
                    return Bundle().apply {
                        putBoolean("result", false)
                        putString("message", "symlink target must be absolute")
                    }
                }
                val targetCanonical = targetFile.canonicalFile
                if (!allRoots().any { isWithin(it, targetCanonical) } || isRootDir(targetCanonical)) {
                    return Bundle().apply {
                        putBoolean("result", false)
                        putString("message", "symlink target outside allowed roots")
                    }
                }
                val parent = file.parentFile
                if (parent == null || !parent.exists() || !isWithin(parent, file) || file.exists()) {
                    return Bundle().apply {
                        putBoolean("result", false)
                        putString("message", "symlink path unavailable")
                    }
                }
                Os.symlink(targetCanonical.path, file.path)
                return Bundle().apply { putBoolean("result", true) }
            } catch (e: Exception) {
                return Bundle().apply {
                    putBoolean("result", false)
                    putString("message", e.message)
                }
            }

            "mt:setLastModified" -> try {
                val file = retrieveFile(documentId, true)
                    ?: return Bundle().apply { putBoolean("result", false) }
                return Bundle().apply {
                    putBoolean("result", file.setLastModified(extras.getLong("time")))
                }
            } catch (e: Exception) {
                return Bundle().apply {
                    putBoolean("result", false)
                    putString("message", e.message)
                }
            }

            else -> return Bundle().apply {
                putBoolean("result", false)
                putString("message", "Unsupported method: $method")
            }
        }
    }

    private fun allRoots(): List<File> = listOfNotNull(dataDir, deDataDir, exDataDir, obbDir)

    private fun isWithin(root: File, target: File): Boolean {
        return try {
            val rootPath = root.canonicalFile.path.trimEnd(File.separatorChar)
            val targetPath = target.canonicalFile.path
            targetPath == rootPath || targetPath.startsWith(rootPath + File.separator)
        } catch (_: Exception) {
            false
        }
    }

    private fun isInAllowedRoots(file: File): Boolean = allRoots().any { isWithin(it, file) }

    private fun isRootDir(file: File): Boolean {
        return try {
            val path = file.canonicalFile.path
            allRoots().any { it.canonicalFile.path == path }
        } catch (_: Exception) {
            false
        }
    }

    private fun isValidDisplayName(name: String): Boolean {
        if (name.isEmpty() || name == "." || name == "..") return false
        if (name.length > 255) return false
        if (name.contains('/') || name.contains('\\') || name.contains('\u0000')) return false
        return true
    }

    /** 递归删除但不跟随符号链接，避免目录内的链接把删除操作带到根目录之外 */
    private fun deleteRecursivelyNoFollow(file: File): Boolean {
        val stat = try {
            Os.lstat(file.path)
        } catch (_: Exception) {
            return !file.exists()
        }
        if (OsConstants.S_ISLNK(stat.st_mode) || !file.isDirectory) {
            return file.delete()
        }
        var ok = true
        file.listFiles()?.forEach { child ->
            if (!deleteRecursivelyNoFollow(child)) ok = false
        }
        if (!file.delete()) ok = false
        return ok
    }

    private fun retrieveFile(documentId: String, check: Boolean = true): File? {
        if (packageName.isEmpty() || documentId == packageName) return null
        if (!documentId.startsWith("$packageName/")) {
            throw FileNotFoundException("$documentId not found")
        }
        val raw = documentId.substring(packageName.length + 1).trimEnd('/')
        if (raw.isEmpty()) return null
        val segments = raw.split('/')
        if (segments.any { it.isEmpty() || it == "." || it == ".." }) {
            throw FileNotFoundException("$documentId not found")
        }
        val rootDirLabel = segments[0]
        val childSegments = segments.drop(1)
        val rootDir = when {
            rootDirLabel.equals(LABEL_DATA_DIR, true) -> dataDir
            rootDirLabel.equals(LABEL_DE_DATA_DIR, true) -> deDataDir
            rootDirLabel.equals(LABEL_EX_DATA_DIR, true) -> exDataDir
            rootDirLabel.equals(LABEL_OBB_DIR, true) -> obbDir
            else -> null
        } ?: throw FileNotFoundException("$documentId not found")
        val file = if (childSegments.isEmpty()) {
            rootDir
        } else {
            File(rootDir, childSegments.joinToString(File.separator))
        }
        if (!isWithin(rootDir, file)) {
            throw FileNotFoundException("$documentId not found")
        }
        if (check) try {
            Os.lstat(file.path)
        } catch (_: Exception) {
            throw FileNotFoundException("$documentId not found")
        }
        return file
    }

    private fun MatrixCursor.appendFileInfo(documentId: String, file: File?): MatrixCursor {
        val finalFile = file ?: retrieveFile(documentId, true)
        ?: run {
            newRow().apply {
                add(DocumentsContract.Document.COLUMN_DOCUMENT_ID, packageName)
                add(DocumentsContract.Document.COLUMN_DISPLAY_NAME, packageName)
                add(DocumentsContract.Document.COLUMN_SIZE, 0L)
                add(
                    DocumentsContract.Document.COLUMN_MIME_TYPE,
                    DocumentsContract.Document.MIME_TYPE_DIR
                )
                add(DocumentsContract.Document.COLUMN_LAST_MODIFIED, 0L)
                add(DocumentsContract.Document.COLUMN_FLAGS, 0)
            }
            return this
        }
        if (!isInAllowedRoots(finalFile)) {
            return this
        }
        var flags = if (finalFile.isDirectory && finalFile.canWrite())
            DocumentsContract.Document.FLAG_DIR_SUPPORTS_CREATE
        else if (finalFile.isFile && finalFile.canWrite())
            DocumentsContract.Document.FLAG_SUPPORTS_WRITE
        else 0
        if (!isRootDir(finalFile) && finalFile.parentFile.let { it != null && it.canWrite() }) {
            flags = flags or DocumentsContract.Document.FLAG_SUPPORTS_DELETE or
                    DocumentsContract.Document.FLAG_SUPPORTS_RENAME or
                    DocumentsContract.Document.FLAG_SUPPORTS_REMOVE or
                    DocumentsContract.Document.FLAG_SUPPORTS_MOVE
        }
        val path = finalFile.path
        var extraInfo = false
        val name = when {
            dataDir.let { it != null && path == it.path } -> LABEL_DATA_DIR
            deDataDir.let { it != null && path == it.path } -> LABEL_DE_DATA_DIR
            exDataDir.let { it != null && path == it.path } -> LABEL_EX_DATA_DIR
            obbDir.let { it != null && path == it.path } -> LABEL_OBB_DIR
            else -> {
                extraInfo = true
                finalFile.name
            }
        }
        val row = newRow().apply {
            add(DocumentsContract.Document.COLUMN_DOCUMENT_ID, documentId)
            add(DocumentsContract.Document.COLUMN_DISPLAY_NAME, name)
            add(DocumentsContract.Document.COLUMN_SIZE, finalFile.length())
            add(DocumentsContract.Document.COLUMN_MIME_TYPE, finalFile.mimeType)
            add(DocumentsContract.Document.COLUMN_LAST_MODIFIED, finalFile.lastModified())
            add(DocumentsContract.Document.COLUMN_FLAGS, flags)
            add(COLUMN_MT_PATH, finalFile.absolutePath)
        }
        if (extraInfo) try {
            buildString {
                val lstat = Os.lstat(path)
                append(lstat.st_mode)
                append('|')
                append(lstat.st_uid)
                append('|')
                append(lstat.st_gid)
                if (OsConstants.S_ISLNK(lstat.st_mode)) {
                    append('|')
                    append(Os.readlink(path))
                }
            }.let { row.add(COLUMN_MT_EXTRAS, it) }
        } catch (_: Exception) {
        }
        return this
    }

    companion object {
        private const val LABEL_DATA_DIR = "data"
        private const val LABEL_DE_DATA_DIR = "user_de_data"
        private const val LABEL_EX_DATA_DIR = "android_data"
        private const val LABEL_OBB_DIR = "android_obb"

        private const val COLUMN_MT_PATH = "mt_path"
        private const val COLUMN_MT_EXTRAS = "mt_extras"

        private fun String.appendChild(name: String) =
            if (endsWith("/")) "$this$name" else "$this/$name"

        private val File.mimeType: String
            get() = if (isDirectory) DocumentsContract.Document.MIME_TYPE_DIR
            else extension.takeIf { it.isNotEmpty() }?.let {
                MimeTypeMap.getSingleton().getMimeTypeFromExtension(it)
            } ?: "application/octet-stream"
    }
}