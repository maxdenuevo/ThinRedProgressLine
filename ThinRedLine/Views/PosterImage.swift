//
//  PosterImage.swift
//  ThinRedLine
//
//  Reusable async poster thumbnail for any `PosterURLProvider` (Movie, TMDBMovie).
//

import SwiftUI

struct PosterImage: View {
    let provider: PosterURLProvider
    var size: String = "w342"

    var body: some View {
        AsyncImage(url: provider.posterURL(size: size)) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFill()
            case .failure:
                placeholder(systemName: "film")
            case .empty:
                ZStack {
                    Color.trplBlack
                    ProgressView().tint(.trplSecondary)
                }
            @unknown default:
                placeholder(systemName: "film")
            }
        }
        .background(Color.trplBlack)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func placeholder(systemName: String) -> some View {
        ZStack {
            Palette.foyer.surface
            Image(systemName: systemName)
                .font(.title2)
                .foregroundStyle(Color.trplSecondary)
        }
    }
}
