import AppKit
import CoreImage

private let renderer = CIContext(options:[.cacheIntermediates:false])
func softened(_ art:NSImage) -> NSImage {
    guard let cg = art.cgImage(forProposedRect:nil,context:nil,hints:nil) else {return art}
    let input = CIImage(cgImage:cg)
    let scale = min(1,500/max(input.extent.width,input.extent.height))
    let layer = input.transformed(by:.init(scaleX:scale,y:scale))
    let blur = layer.clampedToExtent().applyingGaussianBlur(sigma:Double(max(4,layer.extent.height*0.075)))
    guard let result = renderer.createCGImage(blur,from:layer.extent) else {return art}
    return NSImage(cgImage:result,size:art.size)
}
let duskBlur = softened(dusk)

import ImageIO

// Use physical pixels, never NSImage.size (which can reflect a file's print DPI).
func pixelSize(_ image:NSImage) -> CGSize {
    guard let rep = image.representations.max(by:{$0.pixelsWide < $1.pixelsWide}) else {return image.size}
    return CGSize(width:rep.pixelsWide,height:rep.pixelsHigh)
}

// Browsers can publish covers as small as 60 px. Enlarge those smoothly so they
// read as a soft-focus cover instead of a stamp on black.
func enlarged(_ art:NSImage) -> NSImage {
    let size = pixelSize(art), long = max(size.width,size.height)
    guard long > 0, long < 300, let cg = art.cgImage(forProposedRect:nil,context:nil,hints:nil) else {return art}
    let k = 1400/long
    let big = CIImage(cgImage:cg).clampedToExtent().transformed(by:.init(scaleX:k,y:k))
        .applyingGaussianBlur(sigma:Double(k)*0.55)
    guard let out = renderer.createCGImage(big,from:CGRect(x:0,y:0,width:(size.width*k).rounded(),height:(size.height*k).rounded())) else {return art}
    let rep = NSBitmapImageRep(cgImage:out), image = NSImage(size:.init(width:out.width,height:out.height))
    image.addRepresentation(rep)
    return image
}

struct Cover {
    let image:CGImage
    let albumURL:URL?
    let difference:Double
}

// The web player may only publish a 120px image. Use that as a reference
// for matching the original release rather than as a full-window texture.
actor CoverCatalog {
    static let shared = CoverCatalog()
    private let session:URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 6
        config.timeoutIntervalForResource = 12
        config.httpCookieStorage = nil
        config.urlCache = nil
        return URLSession(configuration:config)
    }()
    private struct Release:Decodable {
        let trackName:String?, artistName:String?, collectionName:String?, trackTimeMillis:Int?
        let artworkUrl100:URL?, collectionViewUrl:URL?
        func rank(for track:Track) -> Int {
            let key = track.lookup
            func normalized(_ s:String) -> String {
                Song.normalized(s.replacingOccurrences(of:#"(?i)(?:\s*-\s*(?:single|ep)$|\s*[\(\[]feat\.?.*[\)\]]$)"#,with:"",options:.regularExpression))
            }
            let name = normalized(trackName ?? "")
            let artist = normalized(artistName ?? "")
            let by = normalized(key.artist)
            guard !artist.isEmpty, !by.isEmpty,
                  by == artist || by.contains(artist) || artist.contains(by) ||
                  by.components(separatedBy:"and").first == artist.components(separatedBy:"and").first
                  else {return -1}
            let release = normalized(collectionName ?? ""), album = normalized(track.album)
            let sameAlbum = !album.isEmpty && release == album
            guard !name.isEmpty, name == normalized(key.title) || name == normalized(track.title) else {
                // The catalog can miss a song but list the rest of its album, which has the same cover.
                // Editions often add a suffix, like Deluxe.
                let edition = min(album.count,release.count) >= 4 && (release.hasPrefix(album) || album.hasPrefix(release))
                return artist == by && (sameAlbum || edition) ? (sameAlbum ? 3:1) : -1
            }
            let diff = abs(Double(trackTimeMillis ?? 0)/1000-track.duration)
            return 4 + (sameAlbum ? 10:0) + (artist == by ? 4:0) + (diff < 3 ? 4:0)
        }
    }
    private struct Response:Decodable {let results:[Release]}
    private var lastSearch:[Date] = []
    private var recent:[String:Cover] = [:]
    private var order:[String] = []

    static func decode(_ data:Data) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData,nil) else {return nil}
        return CGImageSourceCreateThumbnailAtIndex(src,0,[
            kCGImageSourceCreateThumbnailFromImageAlways:true,
            kCGImageSourceCreateThumbnailWithTransform:true,
            kCGImageSourceThumbnailMaxPixelSize:1800,
            kCGImageSourceShouldCacheImmediately:true
        ] as CFDictionary)
    }

    // A small RGB grid rejects different covers for singles, remixes and compilations.
    static func grid(_ image:CGImage) -> [UInt8] {
        let n = 12
        var bytes = [UInt8](repeating:0,count:n*n*4)
        bytes.withUnsafeMutableBytes { ptr in
            let ctx = CGContext(data:ptr.baseAddress,width:n,height:n,bitsPerComponent:8,bytesPerRow:n*4,
                                space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
            ctx.interpolationQuality = .high
            ctx.draw(image,in:CGRect(x:0,y:0,width:n,height:n))
        }
        return bytes
    }
    static func distance(_ a:[UInt8],_ b:[UInt8]) -> Double {
        var total = 0
        for i in a.indices where i%4 != 3 {total += abs(Int(a[i])-Int(b[i]))}
        return Double(total)/Double(a.count*3/4)
    }
    private func fetch(_ url:URL, image:Bool) async throws -> Data {
        try Task.checkCancellation()
        guard url.scheme == "https", let host = url.host,
              image ? host.hasSuffix(".mzstatic.com") : host == "itunes.apple.com" else {throw URLError(.badURL)}
        let (data,response) = try await session.data(from:url)
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, data.count < 12_000_000,
              !image || http.mimeType?.hasPrefix("image/") == true else {throw URLError(.badServerResponse)}
        return data
    }

    func upgrade(_ track:Track) async throws -> Cover? {
        guard let data = track.artwork,let original = Self.decode(data), original.width < 1400,
              abs(original.width-original.height) < original.width/10 else {return nil}
        let reference = Self.grid(original)
        let key = [track.id,track.album].joined(separator:"|")
        if let cached = recent[key], Self.distance(reference,Self.grid(cached.image)) < 24 { return cached }
        let info = track.lookup
        let artist = info.artist.replacingOccurrences(of:#"(?i)(?:,| & | and | feat\.? ).*$"#,with:"",options:.regularExpression)
        var seen = Set<URL>()
        if let cover = try await match(track,artist+" "+info.title,original,reference,&seen) {return keep(cover,key)}
        guard !track.album.isEmpty,
              let cover = try await match(track,artist+" "+track.album,original,reference,&seen) else {return nil}
        return keep(cover,key)
    }
    private func keep(_ cover:Cover,_ key:String) -> Cover {
        order.removeAll {$0 == key}
        order.append(key)
        recent[key] = cover
        while order.count > 3 {recent.removeValue(forKey:order.removeFirst())}
        return cover
    }
    private func match(_ track:Track,_ term:String,_ original:CGImage,_ reference:[UInt8],_ seen:inout Set<URL>) async throws -> Cover? {
        lastSearch.removeAll { Date().timeIntervalSince($0) > 60 }
        guard lastSearch.count < 18 else {return nil}
        lastSearch.append(Date())
        var parts = URLComponents(string:"https://itunes.apple.com/search")!
        parts.queryItems = [URLQueryItem(name:"term",value:term), URLQueryItem(name:"media",value:"music"),
                            URLQueryItem(name:"entity",value:"song"), URLQueryItem(name:"limit",value:"15"),
                            URLQueryItem(name:"country",value:"US")]
        guard let search = parts.url else {return nil}
        let result = try await fetch(search,image:false)
        let releases = try JSONDecoder().decode(Response.self,from:result).results
        let ranked = releases.map { ($0,$0.rank(for:track)) }.filter { $0.1 >= 0 }.sorted {$0.1 > $1.1}
        var tried = 0
        for (candidate,_) in ranked {
            try Task.checkCancellation()
            guard let thumbnail = candidate.artworkUrl100,seen.insert(thumbnail).inserted else { continue }
            tried += 1
            if tried > 4 {break}
            guard let small = try? await fetch(thumbnail,image:true),let sample = Self.decode(small),
                  Self.distance(reference,Self.grid(sample)) < 26 else {continue}
            let base = thumbnail.deletingLastPathComponent()
            for edge in [1600,1000,600] where edge > original.width {
                let url = base.appendingPathComponent("\(edge)x\(edge)bb.jpg")
                guard let bytes = try? await fetch(url,image:true),let image = Self.decode(bytes),
                      image.width > original.width, image.height > original.height else {continue}
                let difference = Self.distance(reference,Self.grid(image))
                guard difference < 26 else {break}
                let link = candidate.collectionViewUrl
                let cover = Cover(image:image,albumURL:link?.host == "music.apple.com" && link?.scheme == "https" ? link : nil,difference:difference)
                return cover
            }
        }
        return nil
    }
}
