//
// Wire
// Copyright (C) 2026 Wire Swiss GmbH
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program. If not, see http://www.gnu.org/licenses/.
//

import UIKit

extension ConversationListViewController: UISearchBarDelegate {
    func searchBarCancelButtonClicked(_ searchBar: UISearchBar) {
        searchBar.text = ""
        applySearchText()
    }

    // Nova E2E: eigenständiges Suchfeld (ohne UISearchController) – gleiche Verzögerung wie updateSearchResults
    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        guard navigationItem.searchController == nil else { return }
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(applySearchText), object: nil)
        perform(#selector(applySearchText), with: nil, afterDelay: 0.2)
    }

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
    }
}
